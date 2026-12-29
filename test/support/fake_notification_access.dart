import 'package:aapodcastguru/data/new_episode_notifier.dart';

/// Android's notification permission; [answer] is what the user will say.
class FakeNotificationAccess implements NotificationAccess {
  bool allowed = false;
  bool answer = true;
  int asked = 0;
  int settingsOpened = 0;

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> request() async {
    asked++;
    return allowed = answer;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}
