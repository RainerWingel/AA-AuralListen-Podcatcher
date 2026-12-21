import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../data/settings_keys.dart';
import 'auto_sleep_timer.dart';
import 'battery_optimization.dart';
import 'custom_speeds.dart';
import 'picture_in_picture.dart';
import 'podcast_audio_handler.dart';
import 'sleep_timer.dart';
import 'video_output.dart';

/// The single player instance. Created in main() via AudioService.init and
/// injected with an override (tests inject one with a fake engine).
final audioHandlerProvider = Provider<PodcastAudioHandler>(
  (ref) => throw UnimplementedError('Overridden in main() and in tests'),
);

/// Optionen → Hören → "Bild bei Video-Folgen" (off = sound only).
final videoPictureOnProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.videoPicture)
      .map((value) => value != 'false'),
);

/// Optionen → Hören → "Bild im Bild" (on by default).
final videoPipOnProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.videoPip)
      .map((value) => value != 'false'),
);

/// The small video window when leaving the app (one per app).
final pictureInPictureProvider = Provider<PictureInPicture>((ref) {
  final pip = PlatformPictureInPicture();
  ref.onDispose(pip.dispose);
  return pip;
});

/// Picture of video episodes (one per app, like the player).
final videoOutputProvider = Provider<VideoOutput>((ref) {
  final output = PlatformVideoOutput();
  ref.onDispose(output.dispose);
  return output;
});

/// What is playing / was played last (null = mini player hidden).
/// What the player shows. [MediaItem] compares by id only, so an update of
/// the same episode (corrected duration, playlist offered/active) would be
/// swallowed by Riverpod; this wrapper has no `==` – every update counts.
class PlayerItem {
  const PlayerItem(this.mediaItem);

  final MediaItem? mediaItem;
}

final mediaItemProvider = StreamProvider<PlayerItem>(
  (ref) => ref.watch(audioHandlerProvider).mediaItem.map(PlayerItem.new),
);

final playbackStateProvider = StreamProvider<PlaybackState>(
  (ref) => ref.watch(audioHandlerProvider).playbackState,
);

/// Live position for progress bars; only listened to while a player UI is visible.
final positionProvider = StreamProvider.autoDispose<Duration>(
  (ref) => ref.watch(audioHandlerProvider).positionStream,
);

/// Start times (ms) of the chapters marked "Skip" (in memory only).
final skippedChaptersProvider = StreamProvider.autoDispose
    .family<Set<int>, int>(
      (ref, episodeId) =>
          ref.watch(audioHandlerProvider).chapterSkips.watch(episodeId),
    );

/// One occurrence of a playback problem. Deliberately without `==`: the
/// same problem twice in a row must show the info box twice (a provider only
/// notifies listeners when its value changes).
class PlaybackProblemNotice {
  PlaybackProblemNotice(this.problem);

  final PlaybackProblem problem;
}

/// Playback problems to show as an info box (hang detection, load errors).
final playbackProblemsProvider =
    StreamProvider.autoDispose<PlaybackProblemNotice>(
      (ref) => ref
          .watch(audioHandlerProvider)
          .problems
          .map(PlaybackProblemNotice.new),
    );

/// Sleep timer setting; changes only (the countdown is computed on rebuild).
final sleepTimerProvider = StreamProvider.autoDispose<SleepTimerState>(
  (ref) => ref.watch(audioHandlerProvider).sleepTimerStream,
);

/// The Auto-Sleep-Timer started a timer (info box with "Abbrechen").
final autoSleepStartsProvider = StreamProvider.autoDispose<AutoSleepStart>(
  (ref) =>
      ref.watch(audioHandlerProvider).autoSleepStarts.map(AutoSleepStart.new),
);

/// Shaking extended the sleep timer (info box, haptic feedback).
final sleepExtensionsProvider = StreamProvider.autoDispose<SleepExtension>(
  (ref) =>
      ref.watch(audioHandlerProvider).sleepExtensions.map(SleepExtension.new),
);

/// One extension; without `==` so two in a row both show.
class SleepExtension {
  SleepExtension(this.timer);

  final SleepTimer timer;
}

/// "Schütteln verlängert den Sleep-Timer" (Optionen → Hören); missing = on.
final sleepShakeOnProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.sleepShake)
      .map((value) => value != 'false'),
);

/// One automatic start; without `==` so two starts in a row both show.
class AutoSleepStart {
  AutoSleepStart(this.timer);

  final SleepTimer timer;
}

/// Optionen → Auto-Sleep-Timer.
final autoSleepScheduleProvider = StreamProvider<AutoSleepSchedule>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.autoSleep)
      .map(AutoSleepSchedule.decode),
);

/// Battery optimisation of the app (fake in tests).
final batteryOptimizationProvider = Provider<BatteryOptimization>(
  (ref) => const AndroidBatteryOptimization(),
);

/// Whether the app is "Nicht eingeschränkt"; invalidate after returning
/// from the system dialog or settings.
final batteryExemptProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(batteryOptimizationProvider).isExempt(),
);

/// Playback speed for all podcasts (1 = normal).
final playbackSpeedProvider = StreamProvider.autoDispose<double>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.playbackSpeed)
      .map((value) => double.tryParse(value ?? '') ?? 1),
);

/// The user's own playback speeds, oldest first.
final customSpeedsProvider = StreamProvider.autoDispose<List<double>>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.customSpeeds)
      .map(CustomSpeeds.decode),
);

typedef SpeedSetting = ({double speed, bool perPodcast});

/// Effective playback speed for a podcast: its own, else the global speed
/// (null podcast: the global speed).
final speedSettingProvider = Provider.autoDispose.family<SpeedSetting, int?>((
  ref,
  podcastId,
) {
  final own = podcastId == null
      ? null
      : ref.watch(podcastProvider(podcastId)).value?.speed;
  final global = ref.watch(playbackSpeedProvider).value ?? 1;
  return (speed: own ?? global, perPodcast: own != null);
});

final globalBoostProvider = StreamProvider.autoDispose<double>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.boostDb)
      .map((value) => double.tryParse(value ?? '') ?? 0),
);

typedef BoostSetting = ({double db, bool perPodcast});

/// Effective boost for a podcast: its own value, else the global default.
final boostSettingProvider = Provider.autoDispose.family<BoostSetting, int>((
  ref,
  podcastId,
) {
  final own = ref.watch(podcastProvider(podcastId)).value?.boostDb;
  final global = ref.watch(globalBoostProvider).value ?? 0;
  return (db: own ?? global, perPodcast: own != null);
});
