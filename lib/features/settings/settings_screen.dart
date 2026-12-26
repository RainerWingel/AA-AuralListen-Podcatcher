import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../audio/audio_providers.dart';
import '../../audio/auto_sleep_timer.dart';
import '../../core/app_info.dart';
import '../../core/app_language.dart';
import '../../core/formatting.dart';
import '../../data/playlist_repository.dart' show FinishedRemoval;
import '../../data/providers.dart';
import '../../data/settings_keys.dart';
import '../../data/storage/download_service.dart';
import '../../l10n/app_localizations.dart';
import '../downloads/downloads_screen.dart';
import 'auto_sleep_screen.dart';
import 'backup_flow.dart';
import 'language_picker.dart';
import 'opml_import_flow.dart';

/// Selectable storage limits for downloads.
const _gib = 1024 * 1024 * 1024;
const downloadLimitChoices = <int>[
  1 * _gib,
  2 * _gib,
  5 * _gib,
  10 * _gib,
  20 * _gib,
];

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _chooseLimit(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    final l10n = AppLocalizations.of(context);
    final chosen = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.downloadLimit),
        children: [
          RadioGroup<int>(
            groupValue: current,
            onChanged: (v) => Navigator.of(context).pop(v),
            child: Column(
              children: [
                for (final limit in downloadLimitChoices)
                  RadioListTile<int>(
                    value: limit,
                    title: Text(formatBytes(limit, l10n.localeName)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (chosen == null) return;
    await ref
        .read(settingsRepositoryProvider)
        .set(SettingsKeys.downloadLimitBytes, '$chosen');
    // A smaller limit may require deleting played downloads right away.
    await ref.read(downloadServiceProvider).runMaintenance();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // The language the UI is shown in right now.
    final language = AppLanguage.fromSetting(l10n.localeName) ?? AppLanguage.de;
    final limit =
        ref.watch(downloadLimitProvider).value ??
        DownloadService.defaultLimitBytes;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          SettingsSectionHeader(l10n.settingsSectionAppearance),
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(l10n.language),
            subtitle: Text(languageName(l10n, language)),
            onTap: () => chooseAppLanguage(context, ref, language),
          ),
          ListTile(
            leading: const Icon(Icons.auto_awesome_outlined),
            title: Text(l10n.designTitle),
            subtitle: Text(l10n.designSubtitle),
            onTap: () => context.go(Routes.design),
          ),
          SettingsSectionHeader(l10n.settingsSectionListening),
          ListTile(
            leading: const Icon(Icons.bookmarks_outlined),
            title: Text(l10n.bookmarks),
            onTap: () => context.go(Routes.bookmarks),
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(l10n.history),
            subtitle: Text(l10n.historySubtitle),
            onTap: () => context.go(Routes.history),
          ),
          const _AutoSleepTile(),
          const _SleepShakeTile(),
          const _FinishedRemovalTile(),
          const _VideoPictureTile(),
          const _VideoPipTile(),
          const _BackgroundPlaybackTile(),
          SettingsSectionHeader(l10n.settingsSectionSubscriptions),
          const _BackgroundSearchTile(),
          ListTile(
            leading: const Icon(Icons.file_upload_outlined),
            title: Text(l10n.opmlImport),
            subtitle: Text(l10n.opmlImportSubtitle),
            onTap: () => runOpmlImport(context, ref),
          ),
          SettingsSectionHeader(l10n.settingsSectionDownloads),
          ListTile(
            leading: const Icon(Icons.sd_storage_outlined),
            title: Text(l10n.downloadLimit),
            subtitle: Text(
              '${formatBytes(limit, l10n.localeName)} – ${l10n.downloadLimitHint}',
            ),
            isThreeLine: true,
            onTap: () => _chooseLimit(context, ref, limit),
          ),
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: Text(l10n.cleanUpNow),
            onTap: () => cleanUpDownloads(context, ref),
          ),
          SettingsSectionHeader(l10n.settingsSectionBackup),
          ListTile(
            leading: const Icon(Icons.ios_share),
            title: Text(l10n.opmlExport),
            subtitle: Text(l10n.opmlExportSubtitle),
            onTap: () => exportOpml(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: Text(l10n.backupCreate),
            subtitle: Text(l10n.backupCreateSubtitle),
            onTap: () => createBackup(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.settings_backup_restore),
            title: Text(l10n.backupRestore),
            subtitle: Text(l10n.backupRestoreSubtitle),
            onTap: () => restoreBackup(context, ref),
          ),
          SettingsSectionHeader(l10n.infoTitle),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(l10n.infoAbout),
            subtitle: const Text(appName),
            onTap: () => context.go(Routes.info),
          ),
        ],
      ),
    );
  }
}

class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// Optionen → Auto-Sleep-Timer with what is set right now.
/// "Bild bei Video-Folgen": off shows the cover and plays the sound only
/// (docs/playback.md "Video").
class _VideoPictureTile extends ConsumerWidget {
  const _VideoPictureTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final on = ref.watch(videoPictureOnProvider).value ?? true;
    return SwitchListTile(
      secondary: const Icon(Icons.videocam_outlined),
      title: Text(l10n.videoPicture),
      subtitle: Text(l10n.videoPictureHint),
      isThreeLine: true,
      value: on,
      onChanged: (value) {
        final settings = ref.read(settingsRepositoryProvider);
        unawaited(
          value
              ? settings.remove(SettingsKeys.videoPicture)
              : settings.set(SettingsKeys.videoPicture, 'false'),
        );
      },
    );
  }
}

/// "Bild im Bild": a playing video goes on in a small window when the app
/// is left. Only with "Bild bei Video-Folgen".
class _VideoPipTile extends ConsumerWidget {
  const _VideoPipTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final picture = ref.watch(videoPictureOnProvider).value ?? true;
    final on = ref.watch(videoPipOnProvider).value ?? true;
    return SwitchListTile(
      secondary: const Icon(Icons.picture_in_picture_alt_outlined),
      title: Text(l10n.videoPip),
      subtitle: Text(l10n.videoPipHint),
      value: picture && on,
      onChanged: !picture
          ? null
          : (value) {
              final settings = ref.read(settingsRepositoryProvider);
              unawaited(
                value
                    ? settings.remove(SettingsKeys.videoPip)
                    : settings.set(SettingsKeys.videoPip, 'false'),
              );
            },
    );
  }
}

/// "Schütteln verlängert den Sleep-Timer" (docs/playback.md).
class _SleepShakeTile extends ConsumerWidget {
  const _SleepShakeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final on = ref.watch(sleepShakeOnProvider).value ?? true;
    return SwitchListTile(
      secondary: const Icon(Icons.vibration),
      title: Text(l10n.sleepShake),
      subtitle: Text(l10n.sleepShakeHint),
      isThreeLine: true,
      value: on,
      onChanged: (value) {
        final settings = ref.read(settingsRepositoryProvider);
        unawaited(
          value
              ? settings.remove(SettingsKeys.sleepShake)
              : settings.set(SettingsKeys.sleepShake, 'false'),
        );
      },
    );
  }
}

class _BackgroundSearchTile extends ConsumerWidget {
  const _BackgroundSearchTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final search = ref.watch(backgroundSearchProvider).value;
    return ListTile(
      leading: const Icon(Icons.cloud_sync_outlined),
      title: Text(l10n.backgroundSearch),
      subtitle: Text(
        search == null || !search.on
            ? l10n.backgroundSearchOff
            : [
                l10n.backgroundSearchEvery(search.hours),
                if (search.wifiOnly) l10n.backgroundSearchWifi,
              ].join(' · '),
      ),
      onTap: () => context.go(Routes.backgroundSearch),
    );
  }
}

class _AutoSleepTile extends ConsumerWidget {
  const _AutoSleepTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final schedule =
        ref.watch(autoSleepScheduleProvider).value ?? AutoSleepSchedule();
    final mode = autoSleepModeName(l10n, schedule.mode);
    return ListTile(
      leading: const Icon(Icons.bedtime_outlined),
      title: Text(l10n.autoSleepTitle),
      subtitle: Text(
        schedule.mode == AutoSleepMode.off
            ? mode
            : '$mode · ${sleepTimerName(l10n, schedule.timer)}',
      ),
      onTap: () => context.go(Routes.autoSleep),
    );
  }
}

/// Status of the battery optimisation; tap to fix it (docs/playback.md).
class _BackgroundPlaybackTile extends ConsumerStatefulWidget {
  const _BackgroundPlaybackTile();

  @override
  ConsumerState<_BackgroundPlaybackTile> createState() =>
      _BackgroundPlaybackTileState();
}

class _BackgroundPlaybackTileState
    extends ConsumerState<_BackgroundPlaybackTile> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The user changes the setting in a system screen: re-check on return.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(batteryExemptProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final exempt = ref.watch(batteryExemptProvider).value;
    final battery = ref.read(batteryOptimizationProvider);
    return ListTile(
      leading: Icon(
        exempt == false ? Icons.battery_alert : Icons.battery_charging_full,
        color: exempt == false ? Theme.of(context).colorScheme.error : null,
      ),
      title: Text(l10n.backgroundPlayback),
      subtitle: Text(
        exempt == false
            ? l10n.backgroundPlaybackRestricted
            : l10n.backgroundPlaybackUnrestricted,
      ),
      isThreeLine: exempt == false,
      // Always the app's system settings (Akku → "Nicht eingeschränkt"):
      // the app does not request the exemption itself (docs/playback.md).
      onTap: battery.openAppSettings,
    );
  }
}

/// "Fertige Folgen aus Playlist entfernen": sofort / nach 10 Minuten / nie
/// (user wish 2026-10-06, docs/playlists.md).
class _FinishedRemovalTile extends ConsumerWidget {
  const _FinishedRemovalTile();

  static String label(AppLocalizations l10n, FinishedRemoval value) =>
      switch (value) {
        FinishedRemoval.now => l10n.finishedRemovalNow,
        FinishedRemoval.after5Minutes => l10n.finishedRemovalAfter5Minutes,
        FinishedRemoval.never => l10n.finishedRemovalNever,
      };

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    FinishedRemoval current,
  ) async {
    final l10n = AppLocalizations.of(context);
    final chosen = await showDialog<FinishedRemoval>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.finishedRemoval),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(l10n.finishedRemovalHint),
          ),
          RadioGroup<FinishedRemoval>(
            groupValue: current,
            onChanged: (v) => Navigator.of(context).pop(v),
            child: Column(
              children: [
                for (final value in FinishedRemoval.values)
                  RadioListTile<FinishedRemoval>(
                    value: value,
                    title: Text(label(l10n, value)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (chosen == null || chosen == current) return;
    await ref
        .read(settingsRepositoryProvider)
        .set(SettingsKeys.removeFinished, chosen.name);
    // Items finished earlier follow the new choice right away.
    await ref.read(audioHandlerProvider).cleanUpFinishedPlaylistItems();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final current =
        ref.watch(finishedRemovalProvider).value ?? FinishedRemoval.standard;
    return ListTile(
      leading: const Icon(Icons.playlist_remove),
      title: Text(l10n.finishedRemoval),
      subtitle: Text(label(l10n, current)),
      onTap: () => _choose(context, ref, current),
    );
  }
}
