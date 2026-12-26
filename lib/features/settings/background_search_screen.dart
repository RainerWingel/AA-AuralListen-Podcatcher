import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../audio/audio_providers.dart';
import '../../data/background_search.dart';
import '../../data/providers.dart';
import '../../data/settings_keys.dart';
import '../../l10n/app_localizations.dart';
import 'settings_screen.dart';

/// Optionen → Suche im Hintergrund (user wish 2026-12-26,
/// docs/background-search.md). Every change is saved at once; the app shell
/// passes it on to Android.
class BackgroundSearchScreen extends ConsumerStatefulWidget {
  const BackgroundSearchScreen({super.key});

  static const intervalKey = ValueKey('background-search-interval');

  @override
  ConsumerState<BackgroundSearchScreen> createState() =>
      _BackgroundSearchScreenState();
}

class _BackgroundSearchScreenState
    extends ConsumerState<BackgroundSearchScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Back from the system settings, or a search ran meanwhile.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        ref.invalidate(batteryExemptProvider);
        ref.invalidate(backgroundRunsProvider);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _save(BackgroundSearch settings) => unawaited(
    ref
        .read(settingsRepositoryProvider)
        .set(SettingsKeys.backgroundSearch, settings.encode()),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = ref.watch(backgroundSearchProvider).value;
    if (settings == null) {
      return Scaffold(appBar: AppBar(title: Text(l10n.backgroundSearch)));
    }
    final exempt = ref.watch(batteryExemptProvider).value;
    final runs = ref.watch(backgroundRunsProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.backgroundSearch)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.cloud_sync_outlined),
            title: Text(l10n.backgroundSearchOn),
            subtitle: Text(l10n.backgroundSearchIntro),
            isThreeLine: true,
            value: settings.on,
            onChanged: (on) => _save(settings.copyWith(on: on)),
          ),
          if (settings.on) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SegmentedButton<int>(
                key: BackgroundSearchScreen.intervalKey,
                segments: [
                  for (final hours in BackgroundSearch.intervals)
                    ButtonSegment(
                      value: hours,
                      label: Text(l10n.backgroundSearchEvery(hours)),
                    ),
                ],
                selected: {settings.hours},
                showSelectedIcon: false,
                onSelectionChanged: (v) =>
                    _save(settings.copyWith(hours: v.single)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                l10n.backgroundSearchDelay,
                style: theme.textTheme.bodySmall,
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.wifi),
              title: Text(l10n.backgroundSearchWifi),
              subtitle: Text(l10n.backgroundSearchWifiHint),
              isThreeLine: true,
              value: settings.wifiOnly,
              onChanged: (v) => _save(settings.copyWith(wifiOnly: v)),
            ),
            if (exempt == false)
              ListTile(
                leading: Icon(
                  Icons.battery_alert,
                  color: theme.colorScheme.error,
                ),
                title: Text(l10n.backgroundSearchRestricted),
                onTap: ref.read(batteryOptimizationProvider).openAppSettings,
              ),
          ],
          if (settings.on || runs.isNotEmpty) ...[
            SettingsSectionHeader(l10n.backgroundSearchRuns),
            if (runs.isEmpty)
              ListTile(title: Text(l10n.backgroundSearchNoRuns))
            else
              for (final run in runs)
                ListTile(
                  dense: true,
                  title: Text(
                    DateFormat.MMMEd(l10n.localeName)
                        .add_Hm()
                        .format(run.start),
                  ),
                  trailing: Text(_outcome(l10n, run)),
                ),
          ],
        ],
      ),
    );
  }

  static String _outcome(AppLocalizations l10n, BackgroundRun run) =>
      switch (run.outcome) {
        BackgroundRunOutcome.ok => l10n.backgroundSearchDone(
          run.duration?.inSeconds ?? 0,
        ),
        BackgroundRunOutcome.failed => l10n.backgroundSearchFailed,
        BackgroundRunOutcome.aborted => l10n.backgroundSearchAborted,
        // Android ended the whole app: nobody could note the end.
        BackgroundRunOutcome.running =>
          DateTime.now().difference(run.start) > const Duration(minutes: 15)
              ? l10n.backgroundSearchAborted
              : l10n.backgroundSearchRunning,
      };
}
