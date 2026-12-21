import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../audio/audio_providers.dart';
import '../../audio/custom_speeds.dart';
import '../../audio/podcast_audio_handler.dart';
import '../../data/providers.dart';
import '../../l10n/app_localizations.dart';

/// "1,2x" / "1.2x" in the app language; a second decimal only if needed.
String formatSpeed(AppLocalizations l10n, double speed) =>
    '${_formatNumber(l10n, speed)}x';

String _formatNumber(AppLocalizations l10n, double speed) =>
    NumberFormat('0.0#', l10n.localeName).format(speed);

/// Label of a speed choice: "Aus (1,0x)" for normal speed.
String speedLabel(AppLocalizations l10n, double speed) =>
    speed == 1 ? l10n.speedOff(formatSpeed(l10n, 1)) : formatSpeed(l10n, speed);

/// [podcastId]: the podcast playing now – its own speed can be chosen
/// ("Nur für diesen Podcast", user wish 2026-10-20).
Future<void> showSpeedSheet(BuildContext context, {int? podcastId}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _SpeedSheet(podcastId: podcastId),
    );

class _SpeedSheet extends ConsumerWidget {
  const _SpeedSheet({this.podcastId});

  final int? podcastId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final handler = ref.watch(audioHandlerProvider);
    final setting = ref.watch(speedSettingProvider(podcastId));
    final speed = setting.speed;
    // Nothing is stored for provisional podcasts: no own speed there.
    final provisional = switch (podcastId) {
      final id? => ref.watch(podcastProvider(id)).value?.provisional ?? false,
      null => false,
    };
    // The speed in use is always shown, also one that is no longer kept.
    final custom = {
      ...?ref.watch(customSpeedsProvider).value,
      speed,
    }.where((s) => !PodcastAudioHandler.speeds.contains(s)).toList()..sort();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.speedTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            // Too many for a segmented button: chips wrap on narrow screens.
            Wrap(
              spacing: 8,
              children: [
                for (final s in [...PodcastAudioHandler.speeds, ...custom])
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(speedLabel(l10n, s)),
                    selected: s == speed,
                    onSelected: (_) => handler.setSpeedChoice(
                      s,
                      forPodcastOnly: setting.perPodcast,
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add),
                  label: Text(l10n.speedCustom),
                  onPressed: () async {
                    final entered = await showDialog<double>(
                      context: context,
                      builder: (context) => const _CustomSpeedDialog(),
                    );
                    if (entered == null) return;
                    await handler.setCustomSpeed(
                      entered,
                      forPodcastOnly: setting.perPodcast,
                    );
                  },
                ),
              ],
            ),
            if (podcastId != null && !provisional) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.speedPerPodcast),
                subtitle: Text(l10n.speedPerPodcastHint),
                value: setting.perPodcast,
                onChanged: (perPodcast) => perPodcast
                    ? handler.setSpeedChoice(speed, forPodcastOnly: true)
                    : handler.clearPodcastSpeed(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Number field for "Eigenes Tempo", from [CustomSpeeds.min] to
/// [CustomSpeeds.max] with up to two decimals.
class _CustomSpeedDialog extends StatefulWidget {
  const _CustomSpeedDialog();

  @override
  State<_CustomSpeedDialog> createState() => _CustomSpeedDialogState();
}

class _CustomSpeedDialogState extends State<_CustomSpeedDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final speed = CustomSpeeds.parse(_controller.text);
    if (speed != null) Navigator.of(context).pop(speed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final valid = CustomSpeeds.parse(_controller.text) != null;
    final range = l10n.speedCustomRange(
      _formatNumber(l10n, CustomSpeeds.min),
      _formatNumber(l10n, CustomSpeeds.max),
    );
    return AlertDialog(
      title: Text(l10n.speedCustom),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: InputDecoration(
          suffixText: 'x',
          helperText: '$range\n${l10n.speedCustomKept(CustomSpeeds.maxCount)}',
          helperMaxLines: 4,
          errorText: _controller.text.isEmpty || valid ? null : range,
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: valid ? _submit : null, child: Text(l10n.save)),
      ],
    );
  }
}
