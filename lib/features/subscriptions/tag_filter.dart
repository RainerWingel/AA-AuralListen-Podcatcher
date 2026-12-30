import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/podcast_tags.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';
import 'podcast_tags_section.dart';

/// The tags ticked in the Abos tab. Kept while the app runs, not stored: a
/// forgotten filter must not hide subscriptions for days.
class TagFilter extends Notifier<Set<PodcastTag>> {
  @override
  Set<PodcastTag> build() => const {};

  void toggle(PodcastTag tag) => state = state.contains(tag)
      ? state.difference({tag})
      : state.union({tag});

  void clear() => state = const {};
}

final tagFilterProvider = NotifierProvider<TagFilter, Set<PodcastTag>>(
  TagFilter.new,
);

/// Podcasts with at least one of the ticked tags; null = no filter. Ticked
/// tags no podcast has any more do not count.
final filteredPodcastIdsProvider = Provider.autoDispose<Set<int>?>((ref) {
  final all = ref.watch(podcastTagsProvider).value ?? const {};
  final ticked = ref
      .watch(tagFilterProvider)
      .intersection(sortedTags(all).toSet());
  if (ticked.isEmpty) return null;
  return {
    for (final MapEntry(key: id, value: tags) in all.entries)
      if (tags.any(ticked.contains)) id,
  };
});

/// Button in the Abos tab: marked while a filter is on.
class TagFilterButton extends ConsumerWidget {
  const TagFilterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(filteredPodcastIdsProvider) != null;
    return IconButton(
      tooltip: AppLocalizations.of(context).tagFilter,
      isSelected: active,
      icon: const Icon(Icons.label_outline),
      selectedIcon: const Badge(child: Icon(Icons.label)),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => const _TagFilterSheet(),
      ),
    );
  }
}

/// All tags with a checkbox; the Abos tab behind it follows at once.
class _TagFilterSheet extends ConsumerWidget {
  const _TagFilterSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tags = sortedTags(ref.watch(podcastTagsProvider).value ?? const {});
    final ticked = ref.watch(tagFilterProvider);
    final active = ref.watch(filteredPodcastIdsProvider) != null;
    final filter = ref.read(tagFilterProvider.notifier);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.tagFilter,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: active ? filter.clear : null,
                  child: Text(l10n.tagFilterClear),
                ),
              ],
            ),
            if (tags.isEmpty) Text(l10n.tagFilterEmpty),
            for (final tag in tags)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: ticked.contains(tag),
                onChanged: (_) => filter.toggle(tag),
                title: Text(tagLabel(l10n, tag)),
                secondary: switch (tagIcon(tag)) {
                  final icon? => Icon(icon),
                  null => null,
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Above the grid while a filter is on, so nobody misses the hidden ones.
class TagFilterBar extends ConsumerWidget {
  const TagFilterBar({super.key, required this.shown, required this.total});

  final int shown;
  final int total;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 12, right: 4),
      child: Row(
        children: [
          Expanded(child: Text(l10n.tagFilterActive(shown, total))),
          TextButton(
            onPressed: ref.read(tagFilterProvider.notifier).clear,
            child: Text(l10n.tagFilterClear),
          ),
        ],
      ),
    );
  }
}
