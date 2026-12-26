import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../audio/audio_providers.dart';
import '../audio/podcast_audio_handler.dart';
import '../core/widgets/info_snack_bar.dart';
import '../data/podcast_repository.dart' show RefreshProgress;
import '../data/providers.dart';
import '../features/player/mini_player.dart';
import '../features/settings/auto_sleep_screen.dart' show sleepTimerName;
import '../features/settings/new_language_offer.dart';
import '../l10n/app_localizations.dart';

/// Scaffold with the bottom navigation bar shared by all top-level tabs.
/// The mini player sits between the body and the navigation bar.
class AppShell extends ConsumerWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    ref.listen(playbackProblemsProvider, (_, next) {
      final problem = next.value?.problem;
      if (problem == null) return;
      // Streams the server builds anew per request: offer the download
      // for the episode playing now (docs/playback.md).
      final handler = ref.read(audioHandlerProvider);
      final episodeId = handler.currentEpisodeId;
      final provisional =
          handler.mediaItem.value?.extras?['provisional'] == true;
      final download = episodeId == null || provisional
          ? null
          : SnackBarAction(
              label: l10n.download,
              onPressed: () =>
                  ref.read(downloadServiceProvider).download(episodeId),
            );
      showInfoSnackBar(
        ScaffoldMessenger.of(context),
        switch (problem) {
          PlaybackProblem.loadFailed => l10n.playbackLoadFailed,
          PlaybackProblem.skippedOffline => l10n.playbackSkippedOffline,
          PlaybackProblem.stalled => l10n.playbackStalled,
          PlaybackProblem.brokenDownload => l10n.playbackBrokenDownload,
          PlaybackProblem.episodeGone => l10n.playbackEpisodeGone,
          PlaybackProblem.unsupportedFormat => l10n.playbackUnsupported,
          PlaybackProblem.streamChanged => l10n.playbackStreamChanged,
          PlaybackProblem.streamVaries => l10n.playbackStreamVaries,
        },
        action: switch (problem) {
          PlaybackProblem.streamChanged ||
          PlaybackProblem.streamVaries => download,
          _ => null,
        },
      );
    });
    // At the app start and after every change.
    ref.listen(backgroundSearchProvider, (_, next) {
      if (next.value case final settings?) {
        unawaited(ref.read(backgroundSearchSchedulerProvider).apply(settings));
      }
    });
    ref.listen(autoSleepStartsProvider, (_, next) {
      final start = next.value;
      if (start == null) return;
      showInfoSnackBar(
        ScaffoldMessenger.of(context),
        l10n.autoSleepStarted(sleepTimerName(l10n, start.timer)),
        action: SnackBarAction(
          label: l10n.cancel,
          onPressed: ref.read(audioHandlerProvider).cancelAutoSleepTimer,
        ),
      );
    });
    ref.listen(sleepExtensionsProvider, (_, next) {
      if (next.value == null) return;
      // Felt even with the screen off (system haptics, no permission).
      unawaited(HapticFeedback.heavyImpact());
      showInfoSnackBar(ScaffoldMessenger.of(context), l10n.sleepTimerExtended);
    });
    final progress = ref.watch(refreshProgressProvider).value;
    return Scaffold(
      body: Stack(
        children: [
          navigationShell,
          const NewLanguageOffer(),
          // Floats over the bottom edge, so lists do not jump when it
          // appears (user wish 2026-10-10).
          if (progress != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(child: _RefreshStatus(progress)),
            ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          NavigationBar(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: (index) => navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            ),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: const Icon(Icons.home),
                label: l10n.navHome,
              ),
              NavigationDestination(
                icon: const Icon(Icons.grid_view_outlined),
                selectedIcon: const Icon(Icons.grid_view),
                label: l10n.navSubscriptions,
              ),
              NavigationDestination(
                icon: const Icon(Icons.playlist_play_outlined),
                selectedIcon: const Icon(Icons.playlist_play),
                label: l10n.navPlaylists,
              ),
              NavigationDestination(
                icon: const Icon(Icons.download_outlined),
                selectedIcon: const Icon(Icons.download),
                label: l10n.navDownloads,
              ),
              NavigationDestination(
                icon: const Icon(Icons.settings_outlined),
                selectedIcon: const Icon(Icons.settings),
                label: l10n.navSettings,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Status lines while all feeds are refreshed: one per podcast being
/// refreshed, e.g. "2 von 11 · Freak Show".
class _RefreshStatus extends StatelessWidget {
  const _RefreshStatus(this.progress);

  final RefreshProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Semantics(
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              value: (progress.running.first.number - 1) / progress.total,
              minHeight: 2,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // One line per podcast being refreshed (up to 4 at once).
                  for (final p in progress.running)
                    Text(
                      l10n.refreshProgress(p.number, progress.total, p.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
