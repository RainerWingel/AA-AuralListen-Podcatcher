import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/info_snack_bar.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';

/// Pull-to-refresh handler shared by several screens.
/// Refreshes all feeds that are due and reports moved and failed feeds in a
/// snackbar. [only]: exactly these podcasts instead (tag filter).
Future<void> refreshAllFeeds(
  BuildContext context,
  WidgetRef ref, {
  Set<int>? only,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final repository = ref.read(podcastRepositoryProvider);
  final summary = only == null
      ? await repository.refreshAll()
      : await repository.refreshOnly(only);
  // New episodes may need auto-downloading; played ones may be due for deletion.
  unawaited(ref.read(downloadServiceProvider).runMaintenance());
  final messages = [
    if (summary.moved.isNotEmpty)
      l10n.feedsMoved(summary.moved.length, movedPodcastNames(summary.moved)),
    if (summary.failed > 0) l10n.refreshFailed(summary.failed),
  ];
  if (messages.isNotEmpty) showInfoSnackBar(messenger, messages.join('\n'));
}

/// At most [maxMovedNames] podcast titles for the "moved" message, so a
/// long list never fills the snackbar.
const maxMovedNames = 3;

String movedPodcastNames(List<String> titles) => [
  ...titles.take(maxMovedNames),
  if (titles.length > maxMovedNames) '…',
].join(', ');
