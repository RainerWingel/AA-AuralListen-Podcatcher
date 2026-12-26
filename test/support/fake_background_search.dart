import 'package:aapodcastguru/data/background_search.dart';

/// Records what the app asked Android for.
class FakeBackgroundSearchScheduler implements BackgroundSearchScheduler {
  final applied = <BackgroundSearch>[];
  List<BackgroundRun> latest = [];

  @override
  Future<void> apply(BackgroundSearch settings) async => applied.add(settings);

  @override
  Future<List<BackgroundRun>> runs() async => latest;
}
