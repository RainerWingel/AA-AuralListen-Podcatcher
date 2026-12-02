import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/audio_providers.dart';
import '../../audio/sleep_timer.dart';
import '../../core/formatting.dart';
import '../../core/widgets/cover_image.dart';
import '../../core/widgets/episode_title.dart';
import '../../core/widgets/info_snack_bar.dart';
import '../../core/widgets/text_input_dialog.dart';
import '../../data/chapters/chapter_service.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';
import 'chapter_cover.dart';

/// Current chapter under the seek bar; tap opens the chapter list.
class CurrentChapterLine extends ConsumerWidget {
  const CurrentChapterLine({required this.episodeId, super.key});

  final int episodeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chapters = ref.watch(chaptersProvider(episodeId)).value ?? const [];
    if (chapters.isEmpty) return const SizedBox(height: 8);
    final position =
        ref.watch(positionProvider).value ??
        ref.read(audioHandlerProvider).position;
    final current = currentChapter(chapters, position);
    final l10n = AppLocalizations.of(context);
    return TextButton.icon(
      onPressed: () => showChaptersSheet(context, episodeId),
      icon: const Icon(Icons.format_list_numbered, size: 18),
      label: Text(
        // Before the first chapter starts (e.g. WRINT: 18:00) the list is
        // there all the same (user remark 2026-10-11).
        current == null
            ? l10n.chaptersCount(chapters.length)
            : l10n.chapterCurrent(
                chapters.indexOf(current) + 1,
                chapters.length,
                current.title,
              ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// "Lesezeichen setzen" at the current position: asks for an optional note,
/// stores it and confirms with an info box. The list of the episode's
/// bookmarks opens from a long press on that button (user wish 2026-10-16).
Future<void> addBookmarkHere(
  BuildContext context,
  WidgetRef ref,
  int episodeId,
) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  // Take the position first – playback continues while the dialog is open.
  final position = ref.read(audioHandlerProvider).position;
  final note = await showTextInputDialog(
    context,
    title: l10n.bookmarkAdd,
    confirmLabel: l10n.save,
    label: l10n.bookmarkNote,
    allowEmpty: true,
  );
  if (note == null) return;
  await ref
      .read(bookmarkRepositoryProvider)
      .add(episodeId, position, note: note);
  showInfoSnackBar(messenger, l10n.bookmarkAdded(formatClock(position)));
}

/// Choice of the sleep timer (dialog); the button itself is part of the
/// player's action bar (docs/playback.md).
class SleepTimerButton {
  const SleepTimerButton._();

  static const minuteChoices = [5, 15, 30, 60];

  /// Limits for "Eigene Zeit" (user request: 1 to 3600 minutes).
  static const customMin = 1;
  static const customMax = 3600;

  static Future<void> choose(BuildContext context, WidgetRef ref) async {
    final handler = ref.read(audioHandlerProvider);
    final id = handler.currentEpisodeId;
    // "Bis Ende des Kapitels" only for an episode with chapters (the player
    // shows them, so they are loaded).
    final hasChapters =
        id != null &&
        (ref.read(chaptersProvider(id)).value?.isNotEmpty ?? false);
    final chosen = await pick(
      context,
      current: handler.sleepTimerState.timer,
      chapterChoice: hasChapters,
    );
    if (chosen != null) handler.setSleepTimer(chosen);
  }

  /// Long press: how long the timer still runs, as an info line (user wish
  /// 2026-11-13) – in portrait the button shows no countdown.
  static void showRemaining(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sleep = ref.read(audioHandlerProvider).sleepTimerState;
    final text = switch (sleep.timer) {
      SleepTimerOff() => l10n.sleepTimerInfoOff,
      // Rounded up: 24:10 left reads "noch 25 Minuten".
      SleepTimerAfter() => l10n.sleepTimerInfoLeft(
        ((sleep.remaining ?? Duration.zero).inSeconds / 60).ceil().clamp(
          1,
          SleepTimerButton.customMax,
        ),
      ),
      SleepTimerAtEpisodeEnd() => l10n.sleepTimerInfoEpisodeEnd,
      SleepTimerAtChapterEnd() => l10n.sleepTimerInfoChapterEnd,
    };
    showInfoSnackBar(ScaffoldMessenger.of(context), text);
  }

  /// The choice dialog; null = cancelled. Without [offChoice] there is no
  /// "Aus" (Optionen → Auto-Sleep-Timer: its duration). [chapterChoice]
  /// offers "Bis Ende des Kapitels" (only in the player, for an episode with
  /// chapters).
  static Future<SleepTimer?> pick(
    BuildContext context, {
    required SleepTimer current,
    bool offChoice = true,
    bool chapterChoice = false,
    String? title,
  }) async {
    final l10n = AppLocalizations.of(context);
    final timer = current;
    final customMinutes = switch (timer) {
      SleepTimerAfter(:final duration)
          when !minuteChoices.contains(duration.inMinutes) =>
        duration.inMinutes,
      _ => null,
    };
    final selected = switch (timer) {
      SleepTimerOff() => 'off',
      SleepTimerAfter() when customMinutes != null => 'custom',
      SleepTimerAfter(:final duration) => '${duration.inMinutes}',
      SleepTimerAtEpisodeEnd() => 'end',
      SleepTimerAtChapterEnd() => 'chapter',
    };
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title ?? l10n.sleepTimer),
        children: [
          // Tapping the selected entry counts too (toggleable reports it as
          // null): e.g. to change "Eigene Zeit" or restart the countdown.
          RadioGroup<String>(
            groupValue: selected,
            onChanged: (v) => Navigator.of(context).pop(v ?? selected),
            child: Column(
              children: [
                if (offChoice)
                  RadioListTile(
                    value: 'off',
                    toggleable: true,
                    title: Text(l10n.sleepTimerOff),
                  ),
                for (final m in minuteChoices)
                  RadioListTile(
                    value: '$m',
                    toggleable: true,
                    title: Text(l10n.sleepTimerMinutes(m)),
                  ),
                RadioListTile(
                  value: 'custom',
                  toggleable: true,
                  title: Text(
                    customMinutes == null
                        ? l10n.sleepTimerCustom
                        : l10n.sleepTimerCustomSet(customMinutes),
                  ),
                ),
                if (chapterChoice)
                  RadioListTile(
                    value: 'chapter',
                    toggleable: true,
                    title: Text(l10n.sleepTimerChapterEnd),
                  ),
                RadioListTile(
                  value: 'end',
                  toggleable: true,
                  title: Text(l10n.sleepTimerEpisodeEnd),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (chosen == null) return null;
    if (chosen == 'custom') {
      if (!context.mounted) return null;
      final minutes = await showDialog<int>(
        context: context,
        builder: (_) => _CustomMinutesDialog(
          initial: customMinutes,
          confirmLabel: offChoice ? l10n.sleepTimerStart : l10n.save,
        ),
      );
      if (minutes == null) return null;
      return SleepTimerAfter(Duration(minutes: minutes));
    }
    return switch (chosen) {
      'off' => const SleepTimerOff(),
      'end' => const SleepTimerAtEpisodeEnd(),
      'chapter' => const SleepTimerAtChapterEnd(),
      _ => SleepTimerAfter(Duration(minutes: int.parse(chosen))),
    };
  }
}

/// Number field for "Eigene Zeit": whole minutes from
/// [SleepTimerButton.customMin] to [SleepTimerButton.customMax].
class _CustomMinutesDialog extends StatefulWidget {
  const _CustomMinutesDialog({required this.confirmLabel, this.initial});

  final int? initial;
  final String confirmLabel;

  @override
  State<_CustomMinutesDialog> createState() => _CustomMinutesDialogState();
}

class _CustomMinutesDialogState extends State<_CustomMinutesDialog> {
  late final _controller = TextEditingController(
    text: widget.initial?.toString() ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The entered minutes if valid, otherwise null.
  int? get _minutes {
    final value = int.tryParse(_controller.text);
    if (value == null ||
        value < SleepTimerButton.customMin ||
        value > SleepTimerButton.customMax) {
      return null;
    }
    return value;
  }

  void _submit() {
    final minutes = _minutes;
    if (minutes != null) Navigator.of(context).pop(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final valid = _minutes != null;
    return AlertDialog(
      title: Text(l10n.sleepTimerCustom),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: InputDecoration(
          labelText: l10n.sleepTimerCustomLabel,
          helperText: l10n.sleepTimerCustomRange(
            SleepTimerButton.customMin,
            SleepTimerButton.customMax,
          ),
          errorText: _controller.text.isEmpty || valid
              ? null
              : l10n.sleepTimerCustomRange(
                  SleepTimerButton.customMin,
                  SleepTimerButton.customMax,
                ),
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: valid ? _submit : null,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// Closes a sheet about [episodeId] as soon as another episode is in the
/// player (end of the episode, ⏭ …; user wish 2026-10-06) – it would show
/// the old episode's chapters or bookmarks otherwise.
void _closeOnEpisodeChange(BuildContext context, WidgetRef ref, int episodeId) {
  ref.listen(mediaItemProvider.select((s) => s.value?.mediaItem?.id), (
    _,
    current,
  ) {
    if (current == null || current == '$episodeId') return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    // Something opened above it (e.g. a dialog): remove just the sheet.
    route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
  });
}

/// A sheet opened from the player inherits the theme of the place it was
/// opened from – for the chapter button that is the picture-adapted one
/// (light texts on a dark picture), but the sheet itself is a plain surface
/// that follows the app's light/dark setting (bug 2026-10-19: white text on
/// a light sheet). So the sheet content gets the app theme back.
Widget _onAppTheme(BuildContext context, Widget child) => Theme(
  data: Theme.of(Navigator.of(context, rootNavigator: true).context),
  child: child,
);

Future<void> showChaptersSheet(BuildContext context, int episodeId) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) =>
          _onAppTheme(context, _ChaptersSheet(episodeId: episodeId)),
    );

class _ChaptersSheet extends ConsumerStatefulWidget {
  const _ChaptersSheet({required this.episodeId});

  final int episodeId;

  @override
  ConsumerState<_ChaptersSheet> createState() => _ChaptersSheetState();
}

class _ChaptersSheetState extends ConsumerState<_ChaptersSheet> {
  /// Key of the chapter playing now (only one at a time carries it).
  final _currentKey = GlobalKey();

  /// Start of the chapter the list was last scrolled to; null = not yet.
  int? _scrolledTo;

  /// Brings the playing chapter into view: at once when the list opens, then
  /// smoothly whenever the next chapter starts (user wish 2026-10-10).
  void _scrollToCurrent(int? startMs) {
    if (startMs == null || startMs == _scrolledTo) return;
    final animate = _scrolledTo != null;
    _scrolledTo = startMs;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _currentKey.currentContext;
      if (!mounted || target == null) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignment: 0.5,
          duration: animate ? const Duration(milliseconds: 300) : Duration.zero,
          curve: Curves.easeOut,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final episodeId = widget.episodeId;
    _closeOnEpisodeChange(context, ref, episodeId);
    final l10n = AppLocalizations.of(context);
    final handler = ref.watch(audioHandlerProvider);
    final chapters = ref.watch(chaptersProvider(episodeId)).value ?? const [];
    final position = ref.watch(positionProvider).value ?? handler.position;
    final current = currentChapter(chapters, position);
    _scrollToCurrent(current?.startMs);
    final skipped =
        ref.watch(skippedChaptersProvider(episodeId)).value ?? const {};
    final colors = Theme.of(context).colorScheme;
    final episodeLength = ref.watch(
      mediaItemProvider.select((s) => s.value?.mediaItem?.duration),
    );

    /// Share of chapter [index] already heard (0…1), from the same position
    /// stream as the player's slider; null if its end is unknown.
    double? progressOf(int index) {
      final start = chapters[index].startMs;
      final end = index + 1 < chapters.length
          ? chapters[index + 1].startMs
          : episodeLength?.inMilliseconds;
      if (end == null || end <= start) return null;
      return ((position.inMilliseconds - start) / (end - start)).clamp(
        0.0,
        1.0,
      );
    }

    Future<void> setSkipped(int index, {required bool skip}) =>
        handler.setChapterSkipped(
          episodeId,
          chapters[index].startMs,
          endMs: index + 1 < chapters.length
              ? chapters[index + 1].startMs
              : null,
          skipped: skip,
        );

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.chapters, style: Theme.of(context).textTheme.titleMedium),
            Flexible(
              // All rows are built (a chapter list is short), so the
              // playing one can always be scrolled to.
              child: ListView(
                shrinkWrap: true,
                scrollCacheExtent: const ScrollCacheExtent.pixels(100000),
                children: [
                  for (var index = 0; index < chapters.length; index++)
                    Builder(
                      builder: (context) {
                        final c = chapters[index];
                        final isSkipped = skipped.contains(c.startMs);
                        final start = Text(
                          formatClock(Duration(milliseconds: c.startMs)),
                        );
                        // The chapter playing now: live percentage and a thick bar
                        // across the whole text area, up to the Skip chip (user
                        // wish 2026-10-06).
                        final progress = c == current
                            ? progressOf(index)
                            : null;
                        return ListTile(
                          key: c == current ? _currentKey : null,
                          selected: c == current,
                          selectedTileColor: colors.secondaryContainer,
                          leading: switch (c.imageUrl) {
                            final picture? => ChapterPicture(
                              reference: picture,
                              size: 40,
                              fallback: const CoverImage(url: null, size: 40),
                            ),
                            null => null,
                          },
                          title: Text(
                            c.title,
                            style: isSkipped
                                ? TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                    color: colors.onSurfaceVariant,
                                  )
                                : null,
                          ),
                          subtitle: progress == null
                              ? start
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        start,
                                        const Spacer(),
                                        Text(
                                          l10n.chapterProgress(
                                            (progress * 100).floor(),
                                          ),
                                          style: TextStyle(
                                            color: colors.primary,
                                            fontWeight: FontWeight.w600,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: progress,
                                        minHeight: 8,
                                        backgroundColor: colors.primary
                                            .withValues(alpha: 0.18),
                                      ),
                                    ),
                                  ],
                                ),
                          trailing: FilterChip(
                            label: Text(l10n.chapterSkip),
                            tooltip: l10n.chapterSkipHint,
                            selected: isSkipped,
                            onSelected: (skip) =>
                                unawaited(setSkipped(index, skip: skip)),
                          ),
                          onTap: () async {
                            Navigator.of(context).pop();
                            // Choosing a chapter means: hear it after all.
                            if (isSkipped) await setSkipped(index, skip: false);
                            await handler.seek(
                              Duration(milliseconds: c.startMs),
                            );
                          },
                        );
                      },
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

Future<void> showEpisodeBookmarksSheet(BuildContext context, int episodeId) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) =>
          _onAppTheme(context, _EpisodeBookmarksSheet(episodeId: episodeId)),
    );

class _EpisodeBookmarksSheet extends ConsumerWidget {
  const _EpisodeBookmarksSheet({required this.episodeId});

  final int episodeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _closeOnEpisodeChange(context, ref, episodeId);
    final l10n = AppLocalizations.of(context);
    final bookmarks =
        ref.watch(episodeBookmarksProvider(episodeId)).value ?? const [];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.bookmarks,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final b in bookmarks)
                    BookmarkTile(
                      bookmark: b,
                      onTap: () {
                        Navigator.of(context).pop();
                        unawaited(
                          ref
                              .read(audioHandlerProvider)
                              .seek(Duration(milliseconds: b.positionMs)),
                        );
                      },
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

/// One bookmark: time, note, delete; long press edits the note.
class BookmarkTile extends ConsumerWidget {
  const BookmarkTile({
    required this.bookmark,
    required this.onTap,
    this.subtitle,
    this.leading,
    super.key,
  });

  final Bookmark bookmark;
  final VoidCallback onTap;
  final String? subtitle;
  final Widget? leading;

  Future<void> _editNote(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final note = await showTextInputDialog(
      context,
      title: l10n.bookmarkEditNote,
      confirmLabel: l10n.save,
      label: l10n.bookmarkNote,
      initialValue: bookmark.note ?? '',
      allowEmpty: true,
    );
    if (note != null) {
      await ref.read(bookmarkRepositoryProvider).updateNote(bookmark.id, note);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final time = formatClock(Duration(milliseconds: bookmark.positionMs));
    return ListTile(
      leading: leading ?? const Icon(Icons.bookmark_outline),
      title: Text(bookmark.note ?? time),
      // The subtitle is the episode title (bookmarks list): smaller when the
      // line does not fit into two lines, like in the other lists.
      subtitle: LayoutBuilder(
        builder: (context, constraints) {
          TextSpan line({required bool shrink}) => TextSpan(
            style: DefaultTextStyle.of(context).style,
            children: [
              if (bookmark.note != null) TextSpan(text: time),
              if (bookmark.note != null && subtitle != null)
                const TextSpan(text: ' · '),
              if (subtitle case final title?)
                TextSpan(
                  text: title,
                  style: episodeTitleStyle(context, shrink: shrink),
                ),
            ],
          );
          final shrink = textOverflows(
            context,
            line(shrink: false),
            maxWidth: constraints.maxWidth,
          );
          return Text.rich(line(shrink: shrink));
        },
      ),
      onTap: onTap,
      onLongPress: () => _editNote(context, ref),
      trailing: IconButton(
        tooltip: l10n.delete,
        icon: const Icon(Icons.delete_outline),
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          // Ask first (user wish 2026-10-10).
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(l10n.bookmarkDelete),
              content: Text(l10n.bookmarkDeleteConfirm(bookmark.note ?? time)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(l10n.delete),
                ),
              ],
            ),
          );
          if (confirmed != true) return;
          await ref.read(bookmarkRepositoryProvider).delete(bookmark.id);
          showInfoSnackBar(messenger, l10n.bookmarkDeleted);
        },
      ),
    );
  }
}
