import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart' show Podcast;
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';

/// Optionen → Suche im Hintergrund → Podcasts mit Benachrichtigung: all are
/// on at first, also new subscriptions (docs/background-search.md).
class NotifyPodcastsScreen extends ConsumerWidget {
  const NotifyPodcastsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final podcasts = [
      for (final p in ref.watch(podcastsProvider).value ?? const <Podcast>[])
        if (!p.provisional) p,
    ];
    final repository = ref.read(podcastRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.notifyPodcasts)),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: podcasts.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return SwitchListTile(
              title: Text(
                l10n.notifyAllPodcasts,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              value: podcasts.every((p) => p.notifyNew),
              onChanged: podcasts.isEmpty
                  ? null
                  : (on) =>
                        unawaited(repository.setNotifyNewForAll(enabled: on)),
            );
          }
          final podcast = podcasts[index - 1];
          return SwitchListTile(
            title: Text(
              podcast.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            value: podcast.notifyNew,
            onChanged: (on) =>
                unawaited(repository.setNotifyNew(podcast.id, enabled: on)),
          );
        },
      ),
    );
  }
}
