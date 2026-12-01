import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/app_info.dart';

/// Outcome of downloading a feed.
sealed class FeedFetchResult {
  const FeedFetchResult();
}

/// HTTP 304: the feed did not change since the last refresh.
class FeedNotModified extends FeedFetchResult {
  const FeedNotModified();
}

class FeedFetched extends FeedFetchResult {
  const FeedFetched({
    required this.body,
    required this.finalUrl,
    required this.movedPermanently,
    this.etag,
    this.lastModified,
  });

  final String body;
  final String? etag;
  final String? lastModified;

  /// URL after following redirects.
  final Uri finalUrl;

  /// True if every redirect was permanent (301/308) → the stored feed URL should be updated.
  final bool movedPermanently;
}

/// Network or HTTP error while fetching a feed.
class FeedFetchException implements Exception {
  const FeedFetchException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'FeedFetchException: $message';
}

/// Downloads feeds with conditional GET and manual redirect handling.
class FeedFetcher {
  FeedFetcher(this._client);

  final http.Client _client;

  static const _maxRedirects = 5;

  /// Per request until the headers arrive, and per chunk of the body.
  static const _timeout = Duration(seconds: 30);

  /// Whole download incl. redirects: a server trickling bytes slowly must
  /// not keep a refresh worker (or the OPML import) busy for ever.
  static const totalTimeout = Duration(seconds: 60);

  /// Protects the RAM from absurdly large or endless responses.
  static const maxFeedBytes = 30 * 1024 * 1024;

  static const _userAgent = appUserAgent;

  /// Throws only [FeedFetchException] – every network, stream and redirect
  /// problem of this one download is wrapped into it.
  Future<FeedFetchResult> fetch(
    Uri url, {
    String? etag,
    String? lastModified,
  }) async {
    // Completing it aborts the running request (clients that support it,
    // like the app's IOClient); always completed at the end.
    final abort = Completer<void>();
    var timedOut = false;
    final deadline = Timer(totalTimeout, () {
      timedOut = true;
      if (!abort.isCompleted) abort.complete();
    });
    try {
      return await _fetch(url, etag, lastModified, abort.future);
    } on FeedFetchException {
      if (timedOut) throw const FeedFetchException('Timeout');
      rethrow;
    } on TimeoutException {
      throw const FeedFetchException('Timeout');
    } on Exception catch (e) {
      if (timedOut) throw const FeedFetchException('Timeout');
      throw FeedFetchException('Network error: $e');
    } on ArgumentError catch (e) {
      // E.g. an address the HTTP client cannot handle.
      throw FeedFetchException('Network error: $e');
    } finally {
      deadline.cancel();
      if (!abort.isCompleted) abort.complete();
    }
  }

  Future<FeedFetchResult> _fetch(
    Uri url,
    String? etag,
    String? lastModified,
    Future<void> abort,
  ) async {
    var current = url;
    var allPermanent = true;

    for (var hop = 0; hop <= _maxRedirects; hop++) {
      final request = http.AbortableRequest('GET', current, abortTrigger: abort)
        ..followRedirects = false
        ..headers['User-Agent'] = _userAgent
        ..headers['Accept'] =
            'application/rss+xml, application/xml;q=0.9, text/xml;q=0.8, */*;q=0.5';
      // Only send cache validators for the URL they belong to.
      if (hop == 0) {
        if (etag != null) request.headers['If-None-Match'] = etag;
        if (lastModified != null) {
          request.headers['If-Modified-Since'] = lastModified;
        }
      }

      final response = await _client.send(request).timeout(_timeout);

      final status = response.statusCode;
      if (status >= 300 && status < 400 && status != 304) {
        // Close without reading: a redirect body is not needed.
        await _discard(response);
        final location = response.headers['location'];
        if (location == null) {
          throw FeedFetchException(
            'Redirect without Location',
            statusCode: status,
          );
        }
        allPermanent &= status == 301 || status == 308;
        current = current.resolve(location);
        if (!current.isScheme('http') && !current.isScheme('https')) {
          throw FeedFetchException(
            'Redirect to unsupported address',
            statusCode: status,
          );
        }
        continue;
      }

      if (status == 304) {
        await _discard(response);
        return const FeedNotModified();
      }
      if (status != 200) {
        await _discard(response);
        throw FeedFetchException('HTTP $status', statusCode: status);
      }

      final bytes = await _readLimited(response.stream, abort);
      return FeedFetched(
        body: _decode(bytes, response.headers['content-type']),
        etag: response.headers['etag'],
        lastModified: response.headers['last-modified'],
        finalUrl: current,
        movedPermanently: hop > 0 && allPermanent,
      );
    }
    throw const FeedFetchException('Too many redirects');
  }

  /// Closes the connection without downloading the body (no limit, no
  /// timeout needed).
  static Future<void> _discard(http.StreamedResponse response) =>
      response.stream.listen(null).cancel();

  /// Reads the body with a size limit, an idle timeout per chunk and the
  /// total deadline ([abort]); cancels the stream on every way out.
  Future<List<int>> _readLimited(
    Stream<List<int>> stream,
    Future<void> abort,
  ) async {
    final builder = BytesBuilder(copy: false);
    final done = Completer<List<int>>();
    void fail(Object error) {
      if (!done.isCompleted) done.completeError(error);
    }

    final subscription = stream
        .timeout(_timeout)
        .listen(
          (chunk) {
            builder.add(chunk);
            if (builder.length > maxFeedBytes) {
              fail(const FeedFetchException('Feed too large'));
            }
          },
          onError: (Object error) => fail(error),
          onDone: () {
            if (!done.isCompleted) done.complete(builder.takeBytes());
          },
          cancelOnError: true,
        );
    unawaited(abort.then((_) => fail(const FeedFetchException('Timeout'))));
    try {
      return await done.future;
    } finally {
      await subscription.cancel();
    }
  }

  static final RegExp _xmlEncoding = RegExp(
    r'''<\?xml[^>]*encoding=["']([^"']+)["']''',
    caseSensitive: false,
  );

  String _decode(List<int> bytes, String? contentType) {
    final head = latin1.decode(bytes.take(200).toList());
    final declared =
        _charsetOf(contentType) ?? _xmlEncoding.firstMatch(head)?[1];
    final isLatin1 =
        declared != null &&
        {
          'iso-8859-1',
          'latin1',
          'windows-1252',
        }.contains(declared.toLowerCase());
    final text = isLatin1
        ? latin1.decode(bytes)
        : utf8.decode(bytes, allowMalformed: true);
    // Strip a UTF-8 byte order mark; the XML parser rejects it.
    return text.startsWith('﻿') ? text.substring(1) : text;
  }

  String? _charsetOf(String? contentType) {
    if (contentType == null) return null;
    for (final part in contentType.split(';')) {
      final kv = part.trim().split('=');
      if (kv.length == 2 && kv[0].toLowerCase() == 'charset') {
        return kv[1].replaceAll('"', '').trim();
      }
    }
    return null;
  }
}
