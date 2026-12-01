import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/info_snack_bar.dart';
import '../../data/feed/opml.dart';
import '../../data/feed/rss_parser.dart' show FeedFormatException;
import '../../data/opml_importer.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';

/// OPML files are small; anything larger is certainly not a subscription list.
const _maxOpmlBytes = 5 * 1024 * 1024;

/// Pick file → confirm → import with progress → show summary.
Future<void> runOpmlImport(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void showError(String text) => showInfoSnackBar(messenger, text);

  final List<OpmlFeed> feeds;
  try {
    // FileType.any: Android does not know a MIME type for .opml.
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;
    final file = files.single;
    if ((await file.length() ?? 0) > _maxOpmlBytes) {
      showError(l10n.opmlTooLarge);
      return;
    }
    feeds = parseOpml(
      utf8.decode(await file.readAsBytes(), allowMalformed: true),
    );
  } on FeedFormatException {
    showError(l10n.opmlInvalid);
    return;
  } finally {
    // The picker copies the file into the app cache – remove it (docs/eviction.md).
    await FilePicker.clearTemporaryFiles();
  }

  if (feeds.isEmpty) {
    showError(l10n.opmlEmpty);
    return;
  }
  if (!context.mounted) return;
  await confirmAndImportOpml(context, ref, feeds);
}

/// Confirm → import with progress dialog → summary. Split from [runOpmlImport]
/// so it can be tested without the platform file picker.
@visibleForTesting
Future<void> confirmAndImportOpml(
  BuildContext context,
  WidgetRef ref,
  List<OpmlFeed> feeds,
) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.opmlConfirmTitle),
      content: Text(l10n.opmlConfirmBody(feeds.length)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.opmlImportAction),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final progress = ValueNotifier<int>(0);
  // Dialogs live on the ROOT navigator, while this screen sits in a tab's nested
  // navigator. Popping the nested one would remove the settings page itself and
  // leave a black screen behind the dialog.
  final dialogNavigator = Navigator.of(context, rootNavigator: true);
  // Non-dismissible progress dialog; always closed below, also on errors.
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: ValueListenableBuilder<int>(
          valueListenable: progress,
          builder: (context, done, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: done / feeds.length),
              const SizedBox(height: 16),
              Text(l10n.opmlProgress(done, feeds.length)),
            ],
          ),
        ),
      ),
    ),
  );
  OpmlImportResult? imported;
  try {
    imported = await ref
        .read(opmlImporterProvider)
        .import(feeds, onProgress: (done, _) => progress.value = done);
  } on Exception {
    // Failures of single feeds are part of the result; this is the rest.
  } catch (error, stack) {
    // A programming error: still close the dialog, but keep it visible.
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
  } finally {
    dialogNavigator.pop();
    await dialog;
    progress.dispose();
  }
  final result = imported;
  if (result == null) {
    showInfoSnackBar(messenger, l10n.opmlImportFailed);
    return;
  }

  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.opmlResultTitle),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.opmlResultBody(
                result.added,
                result.alreadySubscribed,
                result.failed.length,
              ),
            ),
            if (result.failed.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(l10n.opmlResultFailedList),
              for (final name in result.failed) Text('• $name'),
            ],
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.ok),
        ),
      ],
    ),
  );
}
