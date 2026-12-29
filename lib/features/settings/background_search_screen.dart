import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../audio/audio_providers.dart';
import '../../core/widgets/info_snack_bar.dart';
import '../../data/background_search.dart';
import '../../data/db/app_database.dart' show Podcast;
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
        ref.invalidate(notificationsAllowedProvider);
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

  /// On only with Android's permission, which is asked for here – not at the
  /// app start.
  Future<void> _setNotify(bool on) async {
    final access = ref.read(notificationAccessProvider);
    if (on && !await access.request()) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      showInfoSnackBar(
        ScaffoldMessenger.of(context),
        l10n.notifyDenied,
        action: SnackBarAction(
          label: l10n.notifySettings,
          onPressed: access.openSettings,
        ),
      );
      return;
    }
    if (!mounted) return;
    ref.invalidate(notificationsAllowedProvider);
    // Read now: the question may have been open for a while.
    final settings = ref.read(backgroundSearchProvider).value;
    if (settings != null) _save(settings.copyWith(notify: on));
  }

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
            SwitchListTile(
              secondary: const Icon(Icons.notifications_outlined),
              title: Text(l10n.notifyNew),
              subtitle: Text(l10n.notifyNewHint),
              isThreeLine: true,
              value: settings.notify,
              onChanged: _setNotify,
            ),
            if (settings.notify) const _NotifyDetails(),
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

/// Below the switched-on notification: which podcasts, and a hint if Android
/// blocks it by now.
class _NotifyDetails extends ConsumerWidget {
  const _NotifyDetails();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final podcasts = [
      for (final p in ref.watch(podcastsProvider).value ?? const <Podcast>[])
        if (!p.provisional) p,
    ];
    final on = podcasts.where((p) => p.notifyNew).length;
    return Column(
      children: [
        if (ref.watch(notificationsAllowedProvider).value == false)
          ListTile(
            leading: Icon(
              Icons.notifications_off_outlined,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(l10n.notifyBlocked),
            onTap: ref.read(notificationAccessProvider).openSettings,
          ),
        ListTile(
          leading: const Icon(Icons.checklist),
          title: Text(l10n.notifyPodcasts),
          subtitle: Text(
            on == podcasts.length
                ? l10n.notifyAll
                : l10n.notifySome(on, podcasts.length),
          ),
          onTap: () => context.go(Routes.notifyPodcasts),
        ),
      ],
    );
  }
}
