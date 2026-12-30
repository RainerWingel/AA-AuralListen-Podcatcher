import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/text_input_dialog.dart';
import '../../data/db/app_database.dart';
import '../../data/podcast_tags.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';

String tagLabel(AppLocalizations l10n, PodcastTag tag) => switch (tag) {
  UserTag(:final name) => name,
  RefreshEveryTag(:final days) => l10n.tagRefreshEvery(days),
};

/// Tags with a function carry a symbol, the user's own ones none.
IconData? tagIcon(PodcastTag tag) => switch (tag) {
  UserTag() => null,
  RefreshEveryTag() => Icons.update,
};

/// "Tags" in the podcast settings (docs/tags.md): all of the user's own tags
/// to tap on or off, then those with a function.
class PodcastTagsSection extends ConsumerWidget {
  const PodcastTagsSection({super.key, required this.podcast});

  final Podcast podcast;

  Future<void> _addNew(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(podcastTagRepositoryProvider);
    final name = await showTextInputDialog(
      context,
      title: l10n.tagNew,
      label: l10n.tagName,
      confirmLabel: l10n.save,
      maxLength: UserTag.maxLength,
    );
    if (name != null) await repo.add(podcast.id, name);
  }

  Future<void> _chooseDays(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(podcastTagRepositoryProvider);
    final range = l10n.tagRefreshDays(RefreshEveryTag.maxDays);
    final text = await showTextInputDialog(
      context,
      title: l10n.tagRefreshChoose,
      label: range,
      confirmLabel: l10n.save,
      initialValue: '${podcast.refreshEveryDays ?? ''}',
      keyboardType: TextInputType.number,
      validate: (text) {
        final days = int.tryParse(text);
        return days == null || days < 1 || days > RefreshEveryTag.maxDays
            ? range
            : null;
      },
    );
    if (text != null) await repo.setRefreshEvery(podcast.id, int.parse(text));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final repo = ref.read(podcastTagRepositoryProvider);
    final all = ref.watch(podcastTagsProvider).value ?? const {};
    final own = all[podcast.id] ?? const <PodcastTag>{};
    final known = sortedTags(all).whereType<UserTag>();
    final days = podcast.refreshEveryDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.tags, style: theme.textTheme.titleSmall),
        Text(l10n.tagsHint, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final tag in known)
              FilterChip(
                label: Text(tag.name),
                selected: own.contains(tag),
                onSelected: (on) => on
                    ? repo.add(podcast.id, tag.name)
                    : repo.remove(podcast.id, tag.name),
              ),
            ActionChip(
              avatar: const Icon(Icons.add),
              label: Text(l10n.tagNew),
              onPressed: () => _addNew(context, ref),
            ),
            if (days == null)
              ActionChip(
                avatar: const Icon(Icons.update),
                label: Text(l10n.tagRefreshChoose),
                onPressed: () => _chooseDays(context, ref),
              )
            else
              InputChip(
                avatar: const Icon(Icons.update),
                label: Text(l10n.tagRefreshEvery(days)),
                selected: true,
                showCheckmark: false,
                onPressed: () => _chooseDays(context, ref),
                onDeleted: () => repo.setRefreshEvery(podcast.id, null),
              ),
          ],
        ),
        if (days != null)
          Text(l10n.tagRefreshHint, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
