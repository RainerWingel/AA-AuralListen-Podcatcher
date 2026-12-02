import 'package:xml/xml.dart';

import '../../core/text_utils.dart';
import '../chapters/parsed_chapter.dart';
import 'feed_dates.dart';

/// Result of parsing an RSS feed – plain data, independent of the database.
class ParsedFeed {
  const ParsedFeed({
    required this.title,
    required this.episodes,
    this.author,
    this.description,
    this.imageUrl,
    this.websiteUrl,
    this.fundingUrl,
    this.fundingLabel,
    this.serial = false,
    this.newFeedUrl,
    this.people = const [],
  });

  final String title;
  final String? author;
  final String? description;
  final String? imageUrl;
  final String? websiteUrl;

  /// First `podcast:funding` link (http/https only) and its text, e.g.
  /// "Unterstütze uns auf Steady".
  final String? fundingUrl;
  final String? fundingLabel;

  /// `itunes:type` = `serial`: episodes are meant to be heard in order.
  final bool serial;

  /// Announced new address of the feed (`<itunes:new-feed-url>`), set by the
  /// publisher when the podcast moves to another host.
  final String? newFeedUrl;
  final List<ParsedEpisode> episodes;

  /// Regular hosts and guests of the podcast (`podcast:person` in the
  /// channel).
  final List<ParsedPerson> people;
}

class ParsedEpisode {
  const ParsedEpisode({
    required this.guid,
    required this.title,
    required this.audioUrl,
    this.audioMimeType,
    this.audioSizeBytes,
    this.notes,
    this.duration,
    this.pubDate,
    this.imageUrl,
    this.chaptersUrl,
    this.theme,
    this.episodeNumber,
    this.season,
    this.chapters = const [],
    this.people = const [],
  });

  final String guid;
  final String title;
  final String audioUrl;
  final String? audioMimeType;
  final int? audioSizeBytes;

  /// Show notes in the stored format (text plus links, see htmlToNotes).
  final String? notes;
  final Duration? duration;
  final DateTime? pubDate;
  final String? imageUrl;
  final String? chaptersUrl;

  /// Sub-series key (see [episodeThemeFromLink]).
  final String? theme;

  /// The feed's episode number (`itunes:episode`), if it has one.
  final int? episodeNumber;

  /// `itunes:season` (≥ 1).
  final int? season;

  /// Podlove Simple Chapters embedded in the feed (`<psc:chapters>`).
  final List<ParsedChapter> chapters;

  /// People of this episode (`podcast:person` in the item). When present
  /// they replace the podcast's people for this episode (Podcasting 2.0
  /// spec).
  final List<ParsedPerson> people;
}

/// A host or guest from `<podcast:person>` (user wish 2026-12-02, research
/// "I11", docs/feeds-and-directories.md).
class ParsedPerson {
  const ParsedPerson({
    required this.name,
    this.role = defaultRole,
    this.imageUrl,
    this.url,
  });

  /// The spec's default when a feed gives no role.
  static const defaultRole = 'host';

  final String name;

  /// Lower case, e.g. `host`, `guest`, `co-host`.
  final String role;

  /// Photo (`img`), http/https only.
  final String? imageUrl;

  /// Page about the person (`href`), http/https only.
  final String? url;

  @override
  bool operator ==(Object other) =>
      other is ParsedPerson &&
      other.name == name &&
      other.role == role &&
      other.imageUrl == imageUrl &&
      other.url == url;

  @override
  int get hashCode => Object.hash(name, role, imageUrl, url);

  @override
  String toString() => 'ParsedPerson($name, $role)';
}

/// At most this many people per podcast or episode (a broken feed must not
/// fill the database).
const maxPeople = 20;

/// Longer names are cut (no real name is that long).
const maxPersonNameLength = 100;

final RegExp _networkLink = RegExp(r'/podcast/(?:\d+-)?([a-z0-9-]+)/');

/// Theme of an episode in a "network" feed that bundles several shows, taken
/// from the episode link, e.g. `…/podcast/85079-zum-thema/173-…` → `zum-thema`
/// (Podigee networks such as WRINT). Null if the link has no such segment.
String? episodeThemeFromLink(String? link) {
  if (link == null) return null;
  return _networkLink.firstMatch(link.toLowerCase())?.group(1);
}

/// Readable name for a theme key: `die-wrintheit` → `Die Wrintheit`.
String themeDisplayName(String theme) => theme
    .split('-')
    .where((w) => w.isNotEmpty)
    .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');

/// Thrown when a document is not a usable podcast feed.
class FeedFormatException implements Exception {
  const FeedFormatException(this.message);

  final String message;

  @override
  String toString() => 'FeedFormatException: $message';
}

/// Parses RSS 2.0 podcast feeds including the `itunes:`, `content:` and
/// Podcasting 2.0 `podcast:` namespaces. Only audio episodes are returned.
class RssParser {
  const RssParser();

  ParsedFeed parse(String xml) {
    final XmlDocument document;
    try {
      document = XmlDocument.parse(xml);
    } on XmlException catch (e) {
      throw FeedFormatException('Invalid XML: ${e.message}');
    }

    final channel = document.rootElement.getElement('channel');
    if (document.rootElement.name.local != 'rss' || channel == null) {
      throw const FeedFormatException('Not an RSS feed');
    }

    final rawTitle = _text(channel.getElement('title'));
    final title = rawTitle == null ? null : cleanTitle(rawTitle);
    if (title == null || title.isEmpty) {
      throw const FeedFormatException('Feed has no title');
    }

    final episodes = <ParsedEpisode>[];
    final seenGuids = <String>{};
    for (final item in channel.findElements('item')) {
      final episode = _parseItem(item);
      // Some feeds contain duplicates; the first occurrence wins.
      if (episode != null && seenGuids.add(episode.guid)) {
        episodes.add(episode);
      }
    }

    final description =
        _text(channel.getElement('description')) ??
        _text(_ns(channel, _Ns.itunes, 'summary'));

    final funding = _ns(channel, _Ns.podcast, 'funding');
    final fundingUrl = _attr(funding, 'url');
    final hasFunding = fundingUrl != null && isWebUrl(fundingUrl);
    final website = _text(channel.getElement('link'));

    return ParsedFeed(
      title: title,
      author: _text(_ns(channel, _Ns.itunes, 'author')),
      description: description == null ? null : htmlToPlainText(description),
      imageUrl:
          _attr(_ns(channel, _Ns.itunes, 'image'), 'href') ??
          _text(channel.getElement('image')?.getElement('url')),
      websiteUrl: website != null && isWebUrl(website) ? website : null,
      fundingUrl: hasFunding ? fundingUrl : null,
      fundingLabel: hasFunding
          ? switch (_text(funding)) {
              final label? => cleanTitle(label),
              null => null,
            }
          : null,
      serial:
          _text(_ns(channel, _Ns.itunes, 'type'))?.toLowerCase() == 'serial',
      newFeedUrl: _text(_ns(channel, _Ns.itunes, 'new-feed-url')),
      episodes: episodes,
      people: _people(channel),
    );
  }

  ParsedEpisode? _parseItem(XmlElement item) {
    final enclosure = item.getElement('enclosure');
    final audioUrl = _attr(enclosure, 'url');
    if (audioUrl == null) return null;

    // Video enclosures too: the player shows their picture (docs/playback.md
    // "Video").
    final mimeType = _attr(enclosure, 'type')?.toLowerCase();

    final rawDescription =
        _text(_ns(item, _Ns.content, 'encoded')) ??
        _text(item.getElement('description')) ??
        _text(_ns(item, _Ns.itunes, 'summary'));

    final size = int.tryParse(_attr(enclosure, 'length') ?? '');

    return ParsedEpisode(
      guid: _text(item.getElement('guid')) ?? audioUrl,
      title: switch (_text(item.getElement('title'))) {
        final t? when cleanTitle(t).isNotEmpty => cleanTitle(t),
        _ => audioUrl,
      },
      audioUrl: audioUrl,
      audioMimeType: mimeType,
      audioSizeBytes: size != null && size > 0 ? size : null,
      notes: rawDescription == null ? null : htmlToNotes(rawDescription),
      duration: parseFeedDuration(_text(_ns(item, _Ns.itunes, 'duration'))),
      pubDate: parseFeedDate(_text(item.getElement('pubDate'))),
      imageUrl: _attr(_ns(item, _Ns.itunes, 'image'), 'href'),
      // The spec says `url`; Podigee writes `href`.
      chaptersUrl:
          _attr(_ns(item, _Ns.podcast, 'chapters'), 'url') ??
          _attr(_ns(item, _Ns.podcast, 'chapters'), 'href'),
      theme: episodeThemeFromLink(_text(item.getElement('link'))),
      episodeNumber: switch (int.tryParse(
        _text(_ns(item, _Ns.itunes, 'episode')) ?? '',
      )) {
        final n? when n >= 0 => n,
        _ => null,
      },
      season: switch (int.tryParse(
        _text(_ns(item, _Ns.itunes, 'season')) ?? '',
      )) {
        final n? when n >= 1 => n,
        _ => null,
      },
      chapters: _pscChapters(item),
      people: _people(item),
    );
  }

  /// `<podcast:person>` children of a channel or item, in feed order.
  /// Without a name a person is skipped; the same person twice counts once.
  List<ParsedPerson> _people(XmlElement parent) {
    final people = <ParsedPerson>[];
    for (final element in parent.childElements) {
      if (element.name.local != 'person' || !_isNs(element, _Ns.podcast)) {
        continue;
      }
      final rawName = _text(element);
      if (rawName == null) continue;
      var name = cleanTitle(rawName);
      if (name.isEmpty) continue;
      if (name.length > maxPersonNameLength) {
        name = name.substring(0, maxPersonNameLength).trim();
      }
      String? web(String attribute) => switch (_attr(element, attribute)) {
        final url? when isWebUrl(url) => url,
        _ => null,
      };
      final person = ParsedPerson(
        name: name,
        role: _attr(element, 'role')?.toLowerCase() ?? ParsedPerson.defaultRole,
        imageUrl: web('img'),
        url: web('href'),
      );
      if (!people.contains(person)) people.add(person);
      if (people.length == maxPeople) break;
    }
    return people;
  }

  List<ParsedChapter> _pscChapters(XmlElement item) {
    final container = _ns(item, _Ns.psc, 'chapters');
    if (container == null) return const [];
    return normalizeChapters([
      for (final c in container.childElements)
        if (c.name.local == 'chapter')
          if (parseChapterTime(c.getAttribute('start')) case final start?)
            ParsedChapter(
              start: start,
              title: (c.getAttribute('title') ?? '').trim(),
              url: _attr(c, 'href'),
              imageUrl: _attr(c, 'image'),
            ),
    ]);
  }

  /// Finds a namespaced child element. Matches by namespace URI; if the feed
  /// forgot to declare the namespace, falls back to the usual prefix.
  XmlElement? _ns(XmlElement parent, _Ns ns, String localName) {
    for (final element in parent.childElements) {
      if (element.name.local == localName && _isNs(element, ns)) {
        return element;
      }
    }
    return null;
  }

  bool _isNs(XmlElement element, _Ns ns) {
    final uri = element.name.namespaceUri;
    if (uri == null) return element.name.prefix == ns.prefix;
    final lower = uri.toLowerCase();
    return ns.uriFragments.any(lower.contains);
  }

  String? _text(XmlElement? element) {
    final text = element?.innerText.trim();
    return text == null || text.isEmpty ? null : text;
  }

  String? _attr(XmlElement? element, String name) {
    final value = element?.getAttribute(name)?.trim();
    return value == null || value.isEmpty ? null : value;
  }
}

enum _Ns {
  itunes('itunes', ['itunes.com/dtds']),
  content('content', ['purl.org/rss/1.0/modules/content']),
  // Early feeds (e.g. Podcasting 2.0 itself) still declare the namespace
  // with the address of its GitHub page.
  podcast('podcast', [
    'podcastindex.org/namespace',
    'podcastindex-org/podcast-namespace',
  ]),
  psc('psc', ['podlove.org/simple-chapters']);

  const _Ns(this.prefix, this.uriFragments);

  final String prefix;
  final List<String> uriFragments;
}
