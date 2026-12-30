import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aapodcastguru/app/app.dart';
import 'package:aapodcastguru/app/router.dart';
import 'package:aapodcastguru/app/routes.dart';
import 'package:aapodcastguru/app/theme.dart';
import 'package:aapodcastguru/audio/audio_providers.dart';
import 'package:aapodcastguru/audio/auto_sleep_timer.dart';
import 'package:aapodcastguru/audio/podcast_audio_handler.dart';
import 'package:aapodcastguru/audio/sleep_timer.dart';
import 'package:aapodcastguru/audio/video_output.dart';
import 'package:aapodcastguru/core/app_info.dart';
import 'package:aapodcastguru/core/app_language.dart';
import 'package:aapodcastguru/core/app_platform.dart';
import 'package:aapodcastguru/core/link_color.dart';
import 'package:aapodcastguru/core/panel_design.dart';
import 'package:aapodcastguru/data/background_search.dart';
import 'package:aapodcastguru/data/db/app_database.dart';
import 'package:aapodcastguru/data/feed/opml.dart';
import 'package:aapodcastguru/data/playback_repository.dart';
import 'package:aapodcastguru/data/playlist_repository.dart';
import 'package:aapodcastguru/data/podcast_repository.dart'
    show RefreshProgress;
import 'package:aapodcastguru/data/providers.dart';
import 'package:aapodcastguru/data/settings_keys.dart';
import 'package:aapodcastguru/data/settings_repository.dart';
import 'package:aapodcastguru/features/episodes/episode_description.dart';
import 'package:aapodcastguru/features/player/chapter_cover.dart';
import 'package:aapodcastguru/features/player/chapter_track_shape.dart';
import 'package:aapodcastguru/features/player/chapters_and_bookmarks.dart';
import 'package:aapodcastguru/features/player/mini_player.dart';
import 'package:aapodcastguru/features/player/panel_background.dart';
import 'package:aapodcastguru/features/player/player_action_bar.dart';
import 'package:aapodcastguru/features/player/player_backdrop.dart';
import 'package:aapodcastguru/features/player/player_controls.dart';
import 'package:aapodcastguru/features/player/player_screen.dart';
import 'package:aapodcastguru/features/player/video_picture.dart';
import 'package:aapodcastguru/features/playlists/playlist_screen.dart';
import 'package:aapodcastguru/features/settings/auto_sleep_screen.dart';
import 'package:aapodcastguru/features/settings/opml_import_flow.dart';
import 'package:aapodcastguru/features/settings/settings_screen.dart';
import 'package:aapodcastguru/features/subscriptions/podcast_detail_screen.dart';
import 'package:drift/drift.dart'
    show OrderingTerm, StringExpressionOperators, Value;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_app_platform.dart';
import 'support/fake_background_search.dart';
import 'support/fake_battery_optimization.dart';
import 'support/fake_download_engine.dart';
import 'support/fake_notification_access.dart';
import 'support/fake_picture_in_picture.dart';
import 'support/fake_player_engine.dart';
import 'support/fake_video_output.dart';
import 'support/id3_builder.dart';

// Feed without images, so no network image loading happens in widget tests.
const _feed = '''
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"
     xmlns:psc="http://podlove.org/simple-chapters">
  <channel>
    <title>Widget-Podcast</title>
    <itunes:author>Tester</itunes:author>
    <item>
      <title>Erste Folge</title>
      <guid>1</guid>
      <pubDate>Tue, 10 Jun 2025 04:00:00 +0000</pubDate>
      <enclosure url="https://example.com/1.mp3" type="audio/mpeg"/>
      <itunes:duration>3900</itunes:duration>
      <psc:chapters>
        <psc:chapter title="Begrüßung" start="00:00:00"/>
        <psc:chapter title="Hauptteil" start="00:10:00"/>
      </psc:chapters>
    </item>
  </channel>
</rss>''';

// A video episode and an audio one, without images.
const _videoFeed = '''
<rss version="2.0">
  <channel>
    <title>Video-Podcast</title>
    <item>
      <title>Folge mit Bild</title><guid>v1</guid>
      <pubDate>Tue, 10 Jun 2025 04:00:00 +0000</pubDate>
      <enclosure url="https://video.example.com/v1.mp4" type="video/mp4"/>
    </item>
    <item>
      <title>Folge ohne Bild</title><guid>a1</guid>
      <pubDate>Mon, 09 Jun 2025 04:00:00 +0000</pubDate>
      <enclosure url="https://video.example.com/a1.mp3" type="audio/mpeg"/>
    </item>
  </channel>
</rss>''';

// Serial podcast with two seasons, without images.
const _seasonFeed = '''
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>Staffel-Podcast</title>
    <itunes:type>serial</itunes:type>
    <item>
      <title>Neue Staffel Teil 1</title><guid>s2e1</guid>
      <pubDate>Tue, 10 Jun 2025 04:00:00 +0000</pubDate>
      <enclosure url="https://seasons.example.com/s2e1.mp3" type="audio/mpeg"/>
      <itunes:season>2</itunes:season><itunes:episode>1</itunes:episode>
    </item>
    <item>
      <title>Erste Staffel Teil 2</title><guid>s1e2</guid>
      <pubDate>Mon, 09 Jun 2025 04:00:00 +0000</pubDate>
      <enclosure url="https://seasons.example.com/s1e2.mp3" type="audio/mpeg"/>
      <itunes:season>1</itunes:season><itunes:episode>2</itunes:episode>
    </item>
    <item>
      <title>Erste Staffel Teil 1</title><guid>s1e1</guid>
      <pubDate>Sun, 08 Jun 2025 04:00:00 +0000</pubDate>
      <enclosure url="https://seasons.example.com/s1e1.mp3" type="audio/mpeg"/>
      <itunes:season>1</itunes:season><itunes:episode>1</itunes:episode>
    </item>
  </channel>
</rss>''';

// Network feed with two themes (like WRINT), without images.
const _themedFeed = '''
<rss><channel><title>WRINT</title>
  <item><title>Thema A</title><guid>1</guid>
    <pubDate>Thu, 17 Sep 2026 08:00:00 +0000</pubDate>
    <link>https://wrint.network.podigee.io/podcast/85079-zum-thema/1-a</link>
    <enclosure url="https://example.com/a.mp3" type="audio/mpeg"/></item>
  <item><title>Wrintheit A</title><guid>2</guid>
    <pubDate>Wed, 16 Sep 2026 08:00:00 +0000</pubDate>
    <link>https://wrint.network.podigee.io/podcast/85056-die-wrintheit/1-a</link>
    <enclosure url="https://example.com/b.mp3" type="audio/mpeg"/></item>
</channel></rss>''';

// Search result without artwork (no image loading in widget tests).
final _itunesJson = jsonEncode({
  'results': [
    {
      'collectionName': 'Widget-Podcast',
      'artistName': 'Tester',
      'feedUrl': 'https://example.com/feed',
      'trackCount': 1,
    },
  ],
});

// "Popular": Apple's chart (ids) and the lookup that adds the feed address.
final _chartJson = jsonEncode({
  'feed': {
    'results': [
      {'id': '555', 'name': 'Beliebter Podcast', 'artistName': 'Star'},
    ],
  },
});
final _lookupJson = jsonEncode({
  'results': [
    {
      'collectionId': 555,
      'feedUrl': 'https://example.com/feed',
      'trackCount': 7,
    },
  ],
});

// "New": freshly added podcasts of fyyd.
final _latestJson = jsonEncode({
  'status': 1,
  'data': [
    {
      'title': 'Frischer Podcast',
      'xmlURL': 'https://example.com/frisch',
      'author': 'Neuling',
      'episode_count': 2,
    },
  ],
});

/// Like pumpAndSettle, but also lets real async work (SQLite, mocked HTTP) run.
/// pumpAndSettle alone never settles while a loading spinner waits for drift.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Optionen → Design (light/dark mode, app color, player panel background).
Future<void> openDesign(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(ListTile, 'Design'));
  await settle(tester);
}

void main() {
  // The addresses fyyd's "new podcasts" list was asked for.
  final latestRequests = <Uri>[];
  // ... and Apple's chart of popular podcasts.
  final chartRequests = <Uri>[];
  late AppDatabase db;
  late FakePlayerEngine engine;
  late PodcastAudioHandler handler;
  late Directory episodesDir;
  late FakeDownloadEngine downloadEngine;
  late FakeBatteryOptimization battery;
  late FakeBackgroundSearchScheduler backgroundSearch;
  late FakeNotificationAccess notificationAccess;
  late FakeAppPlatform appPlatform;
  // Wallpaper color of the simulated phone; null = none (Android < 12).
  Color? wallpaperColor;
  // Wall-clock time the player sees (Auto-Sleep-Timer).
  late DateTime clock;

  setUp(() {
    episodesDir = Directory.systemTemp.createTempSync('widget_episodes_');
    downloadEngine = FakeDownloadEngine(episodesDir);
    battery = FakeBatteryOptimization();
    backgroundSearch = FakeBackgroundSearchScheduler();
    notificationAccess = FakeNotificationAccess();
    appPlatform = FakeAppPlatform();
    wallpaperColor = null;
    // Midday: the Auto-Sleep-Timer (on by default at night) stays out of
    // tests run in the evening.
    clock = DateTime(2026, 6, 1, 12);
    db = AppDatabase.forTesting(NativeDatabase.memory());
    engine = FakePlayerEngine();
    handler = PodcastAudioHandler(
      engine: engine,
      playback: PlaybackRepository(db, DateTime.now),
      settings: SettingsRepository(db),
      playlists: PlaylistRepository(db, DateTime.now),
      now: () => clock,
    );
  });
  // Closing inside the widget test's fake-async zone never completes.
  tearDown(() async {
    await handler.dispose();
    await db.close();
    if (episodesDir.existsSync()) episodesDir.deleteSync(recursive: true);
  });

  /// [language]: stored UI language; null = first start (language picker).
  Future<void> pumpApp(
    WidgetTester tester, {
    String? language = 'de',
    List<Override> overrides = const [],
  }) async {
    if (language != null) {
      await tester.runAsync(
        () => SettingsRepository(db).set(SettingsKeys.language, language),
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...overrides,
          databaseProvider.overrideWithValue(db),
          audioHandlerProvider.overrideWithValue(handler),
          downloadEngineProvider.overrideWithValue(downloadEngine),
          batteryOptimizationProvider.overrideWithValue(battery),
          backgroundSearchSchedulerProvider.overrideWithValue(backgroundSearch),
          notificationAccessProvider.overrideWithValue(notificationAccess),
          appPlatformProvider.overrideWithValue(appPlatform),
          wallpaperColorProvider.overrideWithValue(wallpaperColor),
          episodesDirectoryProvider.overrideWithValue(() async => episodesDir),
          httpClientProvider.overrideWithValue(
            MockClient(
              (request) async => switch (request.url.host) {
                // UTF-8 bytes like a real server (the String constructor
                // would send Latin-1 and break umlauts).
                'example.com' => http.Response.bytes(utf8.encode(_feed), 200),
                'seasons.example.com' => http.Response.bytes(
                  utf8.encode(_seasonFeed),
                  200,
                ),
                'wrint.example.com' => http.Response.bytes(
                  utf8.encode(_themedFeed),
                  200,
                ),
                'video.example.com' => http.Response.bytes(
                  utf8.encode(_videoFeed),
                  200,
                ),
                'itunes.apple.com' => http.Response.bytes(
                  utf8.encode(
                    request.url.path == '/lookup' ? _lookupJson : _itunesJson,
                  ),
                  200,
                ),
                // Apple's chart of popular podcasts.
                'rss.applemarketingtools.com' => (() {
                  chartRequests.add(request.url);
                  return http.Response.bytes(utf8.encode(_chartJson), 200);
                })(),
                'api.fyyd.de' =>
                  request.url.path == '/0.2/podcast/latest'
                      ? (() {
                          latestRequests.add(request.url);
                          return http.Response.bytes(
                            utf8.encode(_latestJson),
                            200,
                          );
                        })()
                      : http.Response('', 500),
                _ => http.Response('', 404),
              },
            ),
          ),
        ],
        child: const AuralListenApp(),
      ),
    );
    await settle(tester);
  }

  Future<void> disposeApp(WidgetTester tester) async {
    // Unmount so drift stream subscriptions are cancelled (DB is closed in tearDown).
    // Stop the player first: its 10-minute pause timer must not outlive the test.
    await tester.runAsync(handler.stop);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    // Pictures still being decoded (the player's blurred backdrop, its
    // brightness measurement) finish and are released.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    // Images (e.g. the icon on the info page) stay in Flutter's global,
    // size-limited image cache; empty it so the leak check sees them freed.
    PaintingBinding.instance.imageCache.clear();
  }

  const timeout = Timeout(Duration(seconds: 60));

  testWidgets(
    'shows German bottom navigation and empty states',
    timeout: timeout,
    (tester) async {
      await pumpApp(tester);

      for (final label in [
        'Start',
        'Abos',
        'Playlists',
        'Downloads',
        'Optionen',
      ]) {
        expect(
          find.widgetWithText(NavigationDestination, label),
          findsOneWidget,
        );
      }
      expect(find.text('Noch keine Folgen'), findsOneWidget);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      expect(find.text('Noch keine Abos'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'adds via RSS URL provisionally, then subscribes',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);

      await tester.tap(find.text('Per RSS-URL hinzufügen'));
      await settle(tester);

      // Invalid input shows an error and keeps the dialog open.
      await tester.enterText(find.byType(TextField), 'kein link');
      await tester.tap(find.text('Hinzufügen'));
      await settle(tester);
      expect(find.text('Das ist keine gültige Adresse.'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'example.com/feed');
      await tester.tap(find.text('Hinzufügen'));
      await settle(tester);

      // Now on the podcast detail screen – provisional.
      expect(find.text('Widget-Podcast'), findsWidgets);
      expect(find.text('Tester'), findsOneWidget);
      expect(find.text('1 Folge'), findsOneWidget);
      expect(find.text('Erste Folge'), findsOneWidget);
      expect(find.textContaining('1 Std. 5 Min.'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Abonnieren'), findsOneWidget);
      // Long press on "1 Folge": average episode length (user wish).
      await tester.longPress(find.text('1 Folge'));
      await settle(tester);
      expect(find.text('Ø 1 Std. 5 Min. pro Folge'), findsOneWidget);
      final podcast = await tester.runAsync(
        () => db.select(db.podcasts).getSingle(),
      );
      expect(podcast!.provisional, isTrue);

      // ⋮ has only "Entfernen".
      await tester.tap(find.byType(PopupMenuButton<void>));
      await settle(tester);
      expect(find.text('Entfernen'), findsOneWidget);
      expect(find.text('Podcast-Einstellungen'), findsNothing);
      expect(find.text('Abo kündigen'), findsNothing);
      Navigator.of(tester.element(find.text('Entfernen'))).pop();
      await settle(tester);

      // Episode menu: only "Abspielen" and "Beschreibung".
      await tester.longPress(find.text('Erste Folge'));
      await settle(tester);
      expect(find.text('Abspielen'), findsOneWidget);
      expect(find.text('Beschreibung'), findsOneWidget);
      expect(find.text('Herunterladen'), findsNothing);
      expect(find.text('Zu Playlist hinzufügen…'), findsNothing);
      expect(find.text('Als gespielt markieren'), findsNothing);
      Navigator.of(tester.element(find.text('Beschreibung'))).pop();
      await settle(tester);

      // Not on Start yet.
      await tester.tap(find.widgetWithText(NavigationDestination, 'Start'));
      await settle(tester);
      expect(find.text('Erste Folge'), findsNothing);

      // Abos: in its own section on top; the menu offers only "Abonnieren".
      ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
          .read(routerProvider)
          .go(Routes.subscriptions);
      await settle(tester);
      expect(find.text('Vorläufig'), findsOneWidget);
      expect(find.byType(ColorFiltered), findsOneWidget);
      // No "unplayed" badge on provisional podcasts.
      expect(find.byType(Badge), findsNothing);
      await tester.longPress(find.text('Widget-Podcast'));
      await settle(tester);
      expect(find.byTooltip('3 Sterne'), findsNothing);
      expect(find.textContaining('in Playlist'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Abonnieren'));
      await settle(tester);
      expect(find.text('„Widget-Podcast“ abonniert'), findsOneWidget);
      expect(find.text('Vorläufig'), findsNothing);
      expect(find.byType(ColorFiltered), findsNothing);
      expect(find.byType(Badge), findsOneWidget);

      // Home shows the episode now.
      await tester.tap(find.widgetWithText(NavigationDestination, 'Start'));
      await settle(tester);
      expect(find.text('Erste Folge'), findsOneWidget);

      // Subscribed: "Deabonnieren" where "Abonnieren" was, not in ⋮.
      ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
          .read(routerProvider)
          .go(Routes.podcast(podcast.id));
      await settle(tester);
      expect(
        find.widgetWithText(OutlinedButton, 'Deabonnieren'),
        findsOneWidget,
      );
      await tester.tap(find.byType(PopupMenuButton<void>));
      await settle(tester);
      expect(find.text('Podcast-Einstellungen'), findsOneWidget);
      expect(find.text('Deabonnieren'), findsOneWidget); // only the button
      expect(find.text('Entfernen'), findsNothing);
      Navigator.of(tester.element(find.text('Podcast-Einstellungen'))).pop();
      await settle(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Deabonnieren'));
      await settle(tester);
      expect(find.text('Deabonnieren?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Deabonnieren'));
      await settle(tester);
      expect(
        await tester.runAsync(() => db.select(db.podcasts).get()),
        isEmpty,
      );

      await disposeApp(tester);
    },
  );

  testWidgets(
    'the Abos search finds only subscribed podcasts and their episodes',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.byTooltip('In Abos suchen'));
      await settle(tester);

      // Podcast by its author, case ignored.
      await tester.enterText(find.byType(TextField), 'tESTER');
      await settle(tester);
      expect(find.text('Podcasts'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Widget-Podcast'), findsOneWidget);

      // Episode by title, from the local database.
      await tester.enterText(find.byType(TextField), 'erste');
      await settle(tester);
      expect(find.text('Folgen'), findsOneWidget);
      expect(find.text('Erste Folge'), findsOneWidget);
      expect(find.text('Podcasts'), findsNothing);

      await tester.enterText(find.byType(TextField), 'gibtsnicht');
      await settle(tester);
      expect(find.text('Nichts gefunden in deinen Abos'), findsOneWidget);

      // Back closes the search and shows the grid again.
      await tester.tap(find.byTooltip('Suche schließen'));
      await settle(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Widget-Podcast'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'search: popular and new podcasts follow the app language',
    timeout: timeout,
    (tester) async {
      latestRequests.clear();
      await pumpApp(tester, language: 'en');
      await tester.tap(find.byTooltip('Search'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'New'));
      await settle(tester);
      expect(latestRequests.single.queryParameters['language'], 'en');
      expect(find.text('Frischer Podcast'), findsOneWidget);

      // Popular: the USA's chart for the English app.
      chartRequests.clear();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Popular'));
      await settle(tester);
      expect(chartRequests.single.path, contains('/us/'));
      expect(find.text('Beliebter Podcast'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'search: buttons for popular and new podcasts',
    timeout: timeout,
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byTooltip('Suchen'));
      await settle(tester);

      // Under the hint, two buttons.
      expect(
        find.text('Durchsucht Apple Podcasts und fyyd.de'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Beliebt'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Neuheiten'), findsOneWidget);

      // Popular: Apple's chart (feed address from the lookup).
      await tester.tap(find.widgetWithText(FilledButton, 'Beliebt'));
      await settle(tester);
      expect(find.text('Beliebter Podcast'), findsOneWidget);
      expect(find.text('Star · 7 Folgen'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNWidgets(2));

      // New: fyyd's freshly added ones, one tap on the other chip.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Neuheiten'));
      await settle(tester);
      expect(find.text('Frischer Podcast'), findsOneWidget);
      expect(find.text('Beliebter Podcast'), findsNothing);

      // Subscribing works like in a search result.
      await tester.tap(find.byTooltip('Hinzufügen'));
      await settle(tester);
      expect(
        find.text('„Frischer Podcast“ vorläufig hinzugefügt'),
        findsOneWidget,
      );

      // Searching clears the list.
      await tester.enterText(find.byType(TextField), 'widget');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('Widget-Podcast'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'searches directories and subscribes from the results',
    timeout: timeout,
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byTooltip('Suchen'));
      await settle(tester);
      expect(find.text('Suche nach Titel, Thema oder Autor'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'widget');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);

      // fyyd is down (HTTP 500), Apple still delivers.
      expect(find.textContaining('fyyd nicht erreichbar'), findsOneWidget);
      expect(find.text('Widget-Podcast'), findsOneWidget);
      expect(find.text('Tester · 1 Folge'), findsOneWidget);

      final plusX = tester.getCenter(find.byIcon(Icons.add_circle_outline)).dx;
      await tester.tap(find.byTooltip('Hinzufügen'));
      await settle(tester);
      // ✓ in the same column as the ⊕ was (user report 2026-10-06).
      expect(tester.getCenter(find.byIcon(Icons.check_circle)).dx, plusX);
      expect(
        find.text('„Widget-Podcast“ vorläufig hinzugefügt'),
        findsOneWidget,
      );
      expect(find.byTooltip('Schon in deinen Abos'), findsOneWidget);

      final podcasts = await tester.runAsync(
        () => db.select(db.podcasts).get(),
      );
      expect(podcasts!.single.title, 'Widget-Podcast');
      expect(podcasts.single.provisional, isTrue);

      await disposeApp(tester);
    },
  );

  // Regression: closing the progress dialog popped the tab's nested navigator
  // instead of the dialog → black screen after the import.
  testWidgets('OPML import returns to the settings screen', timeout: timeout, (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
    await settle(tester);

    // The file picker is a platform plugin; start the flow after picking.
    // The widget's element doubles as its WidgetRef.
    final element = tester.element(find.byType(SettingsScreen));
    final ref = element as WidgetRef;
    unawaited(
      confirmAndImportOpml(element, ref, const [
        OpmlFeed(url: 'https://example.com/feed', title: 'Widget-Podcast'),
        OpmlFeed(url: 'https://kaputt.test/feed', title: 'Kaputt'),
      ]),
    );
    await settle(tester);
    expect(find.text('Abos importieren?'), findsOneWidget);

    await tester.tap(find.text('Importieren'));
    await settle(tester);
    expect(find.text('Import abgeschlossen'), findsOneWidget);
    expect(find.textContaining('Neu: 1'), findsOneWidget);
    expect(find.text('• Kaputt'), findsOneWidget);

    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.widgetWithText(AppBar, 'Einstellungen'), findsOneWidget);
    // Further down the list in the small test window.
    await tester.scrollUntilVisible(find.text('OPML-Datei importieren'), 200);
    expect(find.text('OPML-Datei importieren'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets(
    'plays an episode via mini player and full player',
    timeout: timeout,
    (tester) async {
      // Galaxy S25 screen, so the full player fits without scrolling.
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      // The mini player is always in the tree but empty until something plays.
      final miniPlayerContent = find.descendant(
        of: find.byType(MiniPlayer),
        matching: find.byType(InkWell),
      );
      expect(miniPlayerContent, findsNothing);

      // Subscribe (see test above) to get an episode.
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);

      await tester.tap(find.text('Erste Folge'));
      await settle(tester);

      // Mini player shows the episode and a pause button.
      expect(engine.loadedUri, Uri.parse('https://example.com/1.mp3'));
      expect(
        find.descendant(
          of: find.byType(MiniPlayer),
          matching: find.text('Erste Folge'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Läuft gerade'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);

      // Open the full player.
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.byKey(PlayerActionBar.boostKey), findsOneWidget);

      await tester.tap(find.byTooltip('30 Sekunden vor'));
      await settle(tester);
      expect(handler.position, const Duration(seconds: 30));

      await tester.tap(find.byTooltip('Pause').first);
      await settle(tester);
      expect(engine.calls.last, 'pause');
      expect(find.byTooltip('Abspielen'), findsWidgets);

      await tester.tap(find.byTooltip('Player schließen'));
      await settle(tester);
      expect(find.byType(Slider), findsNothing);

      await disposeApp(tester);
    },
  );

  // Regression (screenshot from the S25): "Einstellungen" wrapped in the tab
  // bar, and long podcast names pushed date/duration out of the episode row.
  testWidgets('layout fits a Galaxy S25 with enlarged font', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.runAsync(() async {
      final podcastId = await db
          .into(db.podcasts)
          .insert(
            PodcastsCompanion.insert(
              feedUrl: 'https://example.com/lang',
              title: 'wrint: gespräche zum runterladen – ein sehr langer Name',
              subscribedAt: DateTime(2026),
            ),
          );
      await db
          .into(db.episodes)
          .insert(
            EpisodesCompanion.insert(
              podcastId: podcastId,
              guid: 'x',
              title: 'Stadt Land Ost West',
              audioUrl: 'https://example.com/x.mp3',
              pubDate: Value(DateTime(2025, 9, 26)),
              durationMs: const Value(4 * 3600 * 1000 + 5 * 60 * 1000),
              addedAt: DateTime(2026),
            ),
          );
    });
    await pumpApp(tester);

    // Widget tests use a font whose glyphs are 1 em wide squares, so real line
    // breaks cannot be measured here (the real look is checked on the S25).
    // Rule instead: no tab label longer than "Downloads", which fits on the S25.
    final labels = tester
        .widgetList<NavigationDestination>(find.byType(NavigationDestination))
        .map((d) => d.label);
    expect(labels, hasLength(5));
    for (final label in labels) {
      expect(
        label.length,
        lessThanOrEqualTo('Downloads'.length),
        reason: label,
      );
    }

    // Date and duration have their own line, separate from the podcast name.
    expect(find.text('26. Sept. 2025 · 4 Std. 5 Min.'), findsOneWidget);
    expect(
      find.text('wrint: gespräche zum runterladen – ein sehr langer Name'),
      findsOneWidget,
    );

    await disposeApp(tester);
  });

  testWidgets(
    'rating a podcast with stars in the Abos menu',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final podcastId = await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      Future<int> rating() async => (await tester.runAsync(
        () => (db.select(
          db.podcasts,
        )..where((p) => p.id.equals(podcastId!))).getSingle(),
      ))!.rating;

      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.longPress(find.text('Widget-Podcast'));
      await settle(tester);
      expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(5));

      await tester.tap(find.byTooltip('3 Sterne'));
      await settle(tester);
      expect(await rating(), 3);
      // Three in the menu plus the "★3" badge on the cover behind it.
      expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));
      // The menu stays open; the same star again removes the rating.
      await tester.tap(find.byTooltip('Bewertung entfernen'));
      await settle(tester);
      expect(await rating(), 0);
      expect(find.byIcon(Icons.star_outline_rounded), findsNWidgets(5));
      expect(find.byIcon(Icons.star_rounded), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'tags: set in the podcast settings, filter and refresh the Abos tab',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      Future<int> subscribe(String url) async {
        final id = await tester.runAsync(
          () => ProviderScope.containerOf(
            tester.element(find.byType(NavigationBar)),
          ).read(podcastRepositoryProvider).subscribe(url),
        );
        await settle(tester); // the open lists read the change first
        return id!;
      }

      final tagged = await subscribe('https://example.com/feed');
      final other = await subscribe('https://wrint.example.com/feed');
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);

      // No tags yet: the button says where they come from.
      await tester.tap(find.byTooltip('Nach Tags filtern'));
      await settle(tester);
      expect(find.textContaining('Noch keine Tags'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);

      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.byType(PopupMenuButton<void>));
      await settle(tester);
      await tester.tap(find.text('Podcast-Einstellungen'));
      await settle(tester);
      Future<void> enter(String chip, String text) async {
        await tester.tap(find.widgetWithText(ActionChip, chip));
        await settle(tester);
        await tester.enterText(find.byType(TextField).last, text);
        await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
        await settle(tester);
      }

      await enter('Neuer Tag…', 'Wissenschaft');
      expect(
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, 'Wissenschaft'))
            .selected,
        isTrue,
      );
      // Not a number of days: the dialog stays open and says so.
      await enter('Nur alle … Tage aktualisieren', '400');
      expect(find.text('Tage (1 bis 365)'), findsWidgets);
      await tester.enterText(find.byType(TextField).last, '50');
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await settle(tester);
      expect(
        find.widgetWithText(InputChip, 'Alle 50 Tage aktualisieren'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute(); // settings
      await settle(tester);
      await tester.binding.handlePopRoute(); // podcast page
      await settle(tester);

      // Filter: only the tagged podcast, and a note about it.
      await tester.tap(find.byTooltip('Nach Tags filtern'));
      await settle(tester);
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      await tester.tap(find.text('Alle 50 Tage aktualisieren'));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('1 von 2 Abos'), findsOneWidget);
      expect(find.text('Widget-Podcast'), findsOneWidget);
      expect(find.text('WRINT'), findsNothing);

      // Pulling down refreshes exactly what is shown, before its time.
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      await tester.runAsync(
        () => db
            .update(db.podcasts)
            .write(PodcastsCompanion(lastRefreshAt: Value(yesterday))),
      );
      await settle(tester);
      await tester.fling(
        find.text('Widget-Podcast'),
        const Offset(0, 400),
        1000,
      );
      await settle(tester);
      Future<bool> refreshed(int id) async => (await tester.runAsync(
        () =>
            (db.select(db.podcasts)..where((p) => p.id.equals(id))).getSingle(),
      ))!.lastRefreshAt!.isAfter(yesterday.add(const Duration(hours: 1)));
      expect(await refreshed(tagged), isTrue);
      expect(await refreshed(other), isFalse);

      await tester.tap(find.text('Alle zeigen'));
      await settle(tester);
      expect(find.text('WRINT'), findsOneWidget);
      expect(find.text('1 von 2 Abos'), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'setting: when finished episodes leave the playlist',
    timeout: timeout,
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      final tile = find.text('Fertige Folgen aus Playlist entfernen');
      // Further down the lazy list (built only when scrolled to).
      await tester.scrollUntilVisible(tile, 200);
      await settle(tester);
      expect(
        find.descendant(
          of: find.ancestor(of: tile, matching: find.byType(ListTile)),
          matching: find.text('Nach 5 Minuten'),
        ),
        findsOneWidget,
      );
      await tester.tap(tile);
      await settle(tester);
      await tester.tap(find.text('Nie'));
      await settle(tester);
      expect(
        await tester.runAsync(
          () => SettingsRepository(db).get(SettingsKeys.removeFinished),
        ),
        'never',
      );
      expect(find.text('Nie'), findsOneWidget); // subtitle

      await disposeApp(tester);
    },
  );

  testWidgets(
    '🔥 on Start for a podcast that is almost never skipped',
    timeout: timeout,
    (tester) async {
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      await settle(tester);
      expect(find.byIcon(Icons.local_fire_department), findsNothing);

      // Nine older episodes heard to the end, "Erste Folge" (10 Jun 2025)
      // still new: 9 of the 10 newest heard → 🔥.
      final podcastId = (await tester.runAsync(
        () => db.select(db.podcasts).getSingle(),
      ))!.id;
      await tester.runAsync(
        () => db.batch(
          (b) => b.insertAll(db.episodes, [
            for (var i = 0; i < 9; i++)
              EpisodesCompanion.insert(
                podcastId: podcastId,
                guid: 'alt-$i',
                title: 'Gehörte Folge $i',
                audioUrl: 'https://example.com/alt-$i.mp3',
                pubDate: Value(DateTime.utc(2025, 5, 1 + i)),
                status: const Value(EpisodeStatus.played),
                finishedListening: const Value(true),
                addedAt: DateTime.utc(2025, 6),
              ),
          ]),
        ),
      );
      await settle(tester);
      final flame = find.descendant(
        of: find.ancestor(
          of: find.text('Erste Folge'),
          matching: find.byType(ListTile),
        ),
        matching: find.byIcon(Icons.local_fire_department),
      );
      expect(flame, findsOneWidget);
      // Played episodes never show it.
      expect(find.byIcon(Icons.local_fire_department), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets('a playlist name can only exist once', timeout: timeout, (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Playlists'));
    await settle(tester);

    // Same name as the default playlist (case and spaces ignored) → error,
    // the dialog stays open.
    await tester.tap(find.byTooltip('Neue Playlist'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), ' wiedergabeliste ');
    await tester.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await settle(tester);
    const taken = 'Eine Playlist mit diesem Namen gibt es schon.';
    expect(find.text(taken), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);

    // Typing removes the message; a new name is accepted.
    await tester.enterText(find.byType(TextField), 'Arbeit');
    await settle(tester);
    expect(find.text(taken), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Anlegen'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Arbeit'), findsOneWidget);

    // Renaming: another playlist's name is refused, its own name is fine.
    await tester.tap(find.text('Arbeit'));
    await settle(tester);
    await tester.tap(find.byType(PopupMenuButton<void>).last);
    await settle(tester);
    await tester.tap(find.text('Umbenennen'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Wiedergabeliste');
    await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
    await settle(tester);
    expect(find.text(taken), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'arbeit');
    await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('arbeit'), findsWidgets);

    await disposeApp(tester);
  });

  testWidgets(
    'a download by hand goes into the target playlist, not from a playlist',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      final playlists = container.read(playlistRepositoryProvider);
      // One step per runAsync: the screens query the database in between.
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      await settle(tester);
      final target = (await tester.runAsync(() => playlists.create('Ziel')))!;
      final other = (await tester.runAsync(() => playlists.create('Andere')))!;
      await settle(tester);
      await tester.runAsync(
        () => db
            .update(db.podcasts)
            .write(
              PodcastsCompanion(
                autoPlaylistId: Value(target),
                autoPlaylistName: const Value('Ziel'),
              ),
            ),
      );
      await settle(tester);
      final episode = (await tester.runAsync(
        () => (db.select(
          db.episodes,
        )..where((e) => e.title.equals('Erste Folge'))).getSingle(),
      ))!;
      await tester.runAsync(() => playlists.add(other, episode.id));
      await settle(tester);
      Future<List<String>> titles(int id) async => (await tester.runAsync(
        () async => [
          for (final e in await playlists.entries(id)) e.episode.title,
        ],
      ))!;
      Future<void> download() async {
        await tester.longPress(find.text('Erste Folge'));
        await settle(tester);
        await tester.tap(find.text('Herunterladen'));
        await settle(tester);
        expect(downloadEngine.active, hasLength(1));
      }

      // Inside another playlist: only the download.
      await tester.tap(find.widgetWithText(NavigationDestination, 'Playlists'));
      await settle(tester);
      await tester.tap(find.text('Andere'));
      await settle(tester);
      await download();
      expect(await titles(target), isEmpty);
      expect(await titles(other), ['Erste Folge']);
      await tester.runAsync(
        () => container
            .read(downloadServiceProvider)
            .cancel(downloadEngine.active.keys.single),
      );
      await settle(tester);

      // On the start page: also into the target playlist.
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Start'));
      await settle(tester);
      await download();
      expect(await titles(target), ['Erste Folge']);

      await disposeApp(tester);
    },
  );

  testWidgets('downloads an episode and deletes it again', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://example.com/feed'),
    );
    await settle(tester);

    // Long press → "Herunterladen".
    await tester.longPress(find.text('Erste Folge'));
    await settle(tester);
    await tester.tap(find.text('Herunterladen'));
    await settle(tester);
    expect(downloadEngine.active, hasLength(1));

    final episodeId = downloadEngine.active.keys.single;
    await tester.runAsync(() => downloadEngine.finish(episodeId, bytes: 2048));
    await settle(tester);
    expect(find.byTooltip('Heruntergeladen'), findsOneWidget);

    // Downloads tab lists it with its size.
    await tester.tap(find.widgetWithText(NavigationDestination, 'Downloads'));
    await settle(tester);
    expect(find.text('Erste Folge'), findsOneWidget);
    expect(find.text('1 MB'), findsOneWidget);

    // Long press → details: full title, author, dates, size, state.
    await tester.longPress(find.text('Erste Folge'));
    await settle(tester);
    expect(find.textContaining('Widget-Podcast'), findsWidgets);
    for (final (label, value) in [
      ('Autor', 'Tester'),
      ('Erschienen', '10. Juni 2025'),
      ('Länge', '1 Std. 5 Min.'),
      ('Download', 'Heruntergeladen'),
      ('Größe', '1 MB'),
      ('Hörstand', 'Neu'),
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
      expect(find.text(value), findsWidgets, reason: value);
    }
    expect(find.text('Heruntergeladen'), findsWidgets);
    // "Beschreibung" swaps the details for the show notes.
    await tester.tap(find.text('Beschreibung'));
    await settle(tester);
    expect(find.text('Hörstand'), findsNothing);
    final notes = find.byWidgetPredicate(
      (w) =>
          w is NotesText ||
          (w is Text &&
              w.data == 'Für diese Folge gibt es keine Beschreibung.'),
    );
    expect(notes, findsOneWidget);
    Navigator.of(tester.element(notes)).pop();
    await settle(tester);

    // The trash asks first; "Abbrechen" keeps the file.
    await tester.tap(find.byTooltip('Download löschen'));
    await settle(tester);
    expect(find.textContaining('vom Gerät löschen?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await settle(tester);
    expect(episodesDir.listSync(), hasLength(1));

    await tester.tap(find.byTooltip('Download löschen'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await settle(tester);
    expect(find.text('Keine Downloads'), findsOneWidget);
    expect(episodesDir.listSync(), isEmpty);

    await disposeApp(tester);
  });

  testWidgets(
    'adds to a playlist, plays from it, swipes it away',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);

      // Only the default playlist exists → added directly.
      await tester.longPress(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.text('Zu Playlist hinzufügen…'));
      await settle(tester);
      expect(find.text('Zu „Wiedergabeliste“ hinzugefügt'), findsOneWidget);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Playlists'));
      await settle(tester);
      expect(find.text('1 Folge · 1 Std. 5 Min.'), findsOneWidget);

      await tester.tap(find.text('Wiedergabeliste'));
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      expect(handler.activePlaylistId, isNotNull);

      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      expect(find.text('Aus Playlist „Wiedergabeliste“'), findsOneWidget);
      expect(find.byTooltip('Nächste Folge'), findsOneWidget);
      await tester.tap(find.byTooltip('Player schließen'));
      await settle(tester);

      // The mini player shows the title too – swipe the playlist row.
      await tester.drag(
        find.descendant(
          of: find.byType(Dismissible),
          matching: find.text('Erste Folge'),
        ),
        const Offset(-600, 0),
      );
      await settle(tester);
      expect(find.text('Aus der Playlist entfernt'), findsOneWidget);
      expect(find.text('Diese Playlist ist leer'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets('theme checkboxes limit auto-download', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    final podcastId = await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://wrint.example.com/feed'),
    );
    await settle(tester);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
    await settle(tester);
    await tester.tap(find.text('WRINT'));
    await settle(tester);
    await tester.tap(find.byType(PopupMenuButton<void>));
    await settle(tester);
    await tester.tap(find.text('Podcast-Einstellungen'));
    await settle(tester);

    expect(find.text('Themen für Auto-Download und Playlist'), findsOneWidget);
    expect(find.text('Zum Thema'), findsOneWidget);
    expect(find.text('Die Wrintheit'), findsOneWidget);

    // First choose the themes (below the fold – scroll like a user would),
    // then switch auto-download on.
    await tester.ensureVisible(find.text('Die Wrintheit'));
    await settle(tester);
    await tester.tap(find.text('Die Wrintheit'));
    await settle(tester);
    await tester.ensureVisible(find.text('Immer'));
    await settle(tester);
    await tester.tap(find.text('Immer'));
    await settle(tester);

    final podcast = await tester.runAsync(
      () => (db.select(
        db.podcasts,
      )..where((p) => p.id.equals(podcastId!))).getSingle(),
    );
    expect(podcast!.autoDownloadThemes, '["zum-thema"]');
    expect(podcast.autoDownloadMode, AutoDownloadMode.always);
    // Nothing starts while the settings are still being chosen …
    expect(downloadEngine.active, isEmpty);

    // Long press on a topic: 5th entry "Neue automatisch als gespielt
    // markieren", checkable, stored at once (user wish 2026-10-06).
    // (Scrolled out of view by the mode choice above.)
    await tester.ensureVisible(find.text('Die Wrintheit'));
    await settle(tester);
    await tester.longPress(find.text('Die Wrintheit'));
    await settle(tester);
    final autoPlayed = find.widgetWithText(
      CheckboxListTile,
      'Neue automatisch als gespielt markieren',
    );
    expect(autoPlayed, findsOneWidget);
    expect(tester.widget<CheckboxListTile>(autoPlayed).value, isFalse);
    await tester.tap(autoPlayed);
    await settle(tester);
    expect(tester.widget<CheckboxListTile>(autoPlayed).value, isTrue);
    final marked = await tester.runAsync(
      () => (db.select(
        db.podcasts,
      )..where((p) => p.id.equals(podcastId!))).getSingle(),
    );
    expect(marked!.autoPlayedThemes, '["die-wrintheit"]');
    Navigator.of(tester.element(autoPlayed)).pop();
    await settle(tester);

    // … the number is choosable, and closing the sheet applies it all.
    await tester.tap(find.widgetWithText(SegmentedButton<int>, '1'));
    await settle(tester);
    // Close with Android's back button.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Themen für Auto-Download und Playlist'), findsNothing);
    // Only the selected theme was queued.
    expect(downloadEngine.active, hasLength(1));

    await disposeApp(tester);
  });

  testWidgets(
    'numbered feed: feed numbers or own count with offset',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      // The feed numbers its (only) episode 42.
      await tester.runAsync(
        () => db
            .update(db.episodes)
            .write(const EpisodesCompanion(episodeNumber: Value(42))),
      );
      await settle(tester);
      Finder coverNumber(String n) =>
          find.descendant(of: find.byType(RotatedBox), matching: find.text(n));
      expect(coverNumber('42'), findsOneWidget);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.byType(PopupMenuButton<void>));
      await settle(tester);
      await tester.tap(find.text('Podcast-Einstellungen'));
      await settle(tester);
      await tester.ensureVisible(find.text('Versatz der Zählung'));
      await settle(tester);
      // Feed numbers: the offset is not available.
      expect(
        find.text('Der Versatz gilt nur für die eigene Zählung.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Eigene Zählung'));
      await settle(tester);
      await tester.tap(find.byTooltip('Erhöhen'));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      // Own count (1) + offset 1.
      expect(coverNumber('2'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets('episode number on the cover, with an offset', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://example.com/feed'),
    );
    await settle(tester);
    Finder coverNumber(String n) =>
        find.descendant(of: find.byType(RotatedBox), matching: find.text(n));
    // On by default: the only (oldest) episode is number 1.
    expect(coverNumber('1'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
    await settle(tester);
    await tester.tap(find.text('Widget-Podcast'));
    await settle(tester);
    await tester.tap(find.byType(PopupMenuButton<void>));
    await settle(tester);
    await tester.tap(find.text('Podcast-Einstellungen'));
    await settle(tester);
    await tester.ensureVisible(find.text('Versatz der Zählung'));
    await settle(tester);
    await tester.tap(find.byTooltip('Erhöhen'));
    await settle(tester);
    await tester.tap(find.byTooltip('Erhöhen'));
    await settle(tester);
    // Typing works too: −1 makes the first episode 0.
    await tester.enterText(
      find
          .descendant(of: find.byType(Row), matching: find.byType(TextField))
          .last,
      '-1',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    await tester.binding.handlePopRoute(); // close the settings
    await settle(tester);
    expect(coverNumber('0'), findsOneWidget);

    // Switched off: no number.
    await tester.tap(find.byType(PopupMenuButton<void>));
    await settle(tester);
    await tester.tap(find.text('Podcast-Einstellungen'));
    await settle(tester);
    await tester.ensureVisible(find.text('Folgennummer am Cover'));
    await settle(tester);
    await tester.tap(find.text('Folgennummer am Cover'));
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(RotatedBox), findsNothing);

    await disposeApp(tester);
  });

  testWidgets(
    'podcast settings: skip intro and outro (user choice 2026-12-02)',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.byType(PopupMenuButton<void>));
      await settle(tester);
      await tester.tap(find.text('Podcast-Einstellungen'));
      await settle(tester);

      final intro = find.widgetWithText(ListTile, 'Intro überspringen');
      await tester.ensureVisible(intro);
      await settle(tester);
      expect(
        find.descendant(of: intro, matching: find.text('Aus')),
        findsOneWidget,
      );
      await tester.tap(intro);
      await settle(tester);
      await tester.tap(find.text('30 Sekunden'));
      await settle(tester);
      expect(
        find.descendant(of: intro, matching: find.text('30 Sekunden')),
        findsOneWidget,
      );

      // Own time for the outro: 1 to 900 seconds.
      final outro = find.widgetWithText(ListTile, 'Outro überspringen');
      await tester.tap(outro);
      await settle(tester);
      await tester.tap(find.text('Eigene Zeit…'));
      await settle(tester);
      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, '901');
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      expect(find.text('1 bis 900 Sekunden'), findsWidgets);
      await tester.enterText(field, '42');
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      expect(
        find.descendant(of: outro, matching: find.text('42 Sekunden')),
        findsOneWidget,
      );
      final podcast = await tester.runAsync(
        () => db.select(db.podcasts).getSingle(),
      );
      expect((podcast!.skipIntroSeconds, podcast.skipOutroSeconds), (30, 42));

      await disposeApp(tester);
    },
  );

  testWidgets(
    'a target playlist for auto-downloads can be chosen',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final podcastId = await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.byType(PopupMenuButton<void>));
      await settle(tester);
      await tester.tap(find.text('Podcast-Einstellungen'));
      await settle(tester);

      final row = find.widgetWithText(
        ListTile,
        'Neue Folgen zur Playlist hinzufügen',
      );
      await tester.ensureVisible(row);
      await settle(tester);
      expect(
        find.descendant(of: row, matching: find.text('Keine')),
        findsOneWidget,
      );
      await tester.tap(row);
      await settle(tester);
      await tester.tap(find.text('Wiedergabeliste'));
      await settle(tester);
      expect(
        find.descendant(of: row, matching: find.text('Wiedergabeliste')),
        findsOneWidget,
      );
      final podcast = await tester.runAsync(
        () => (db.select(
          db.podcasts,
        )..where((p) => p.id.equals(podcastId!))).getSingle(),
      );
      expect(podcast!.autoPlaylistName, 'Wiedergabeliste');
      expect(podcast.autoPlaylistId, isNotNull);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'long press on a topic fills a playlist with that topic',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://wrint.example.com/feed'),
      );
      final playlistId = (await tester.runAsync(
        () => db.select(db.playlists).getSingle(),
      ))!.id;
      await settle(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('WRINT'));
      await settle(tester);
      await tester.tap(find.byType(PopupMenuButton<void>));
      await settle(tester);
      await tester.tap(find.text('Podcast-Einstellungen'));
      await settle(tester);
      Future<void> playTopicAll() async {
        await tester.ensureVisible(find.text('Die Wrintheit'));
        await settle(tester);
        await tester.longPress(find.text('Die Wrintheit'));
        await settle(tester);
        // The menu is limited to the topic: 1 of the 2 unplayed episodes.
        expect(find.text('WRINT · Die Wrintheit'), findsOneWidget);
        expect(
          find.descendant(
            of: find.widgetWithText(
              ListTile,
              'Alle ungespielten Episoden in Playlist',
            ),
            matching: find.text('1 Folge'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Alle ungespielten Episoden in Playlist'));
        await settle(tester);
      }

      await playTopicAll();
      final entries = await tester.runAsync(
        () => container.read(playlistRepositoryProvider).entries(playlistId),
      );
      expect(entries!.map((e) => e.episode.title), ['Wrintheit A']);
      expect(
        find.text('1 Folge zu „Wiedergabeliste“ hinzugefügt.'),
        findsOneWidget,
      );
      // Only added, nothing plays (user wish 2026-10-04).
      expect(handler.currentEpisodeId, isNull);

      // Again: nothing is added twice.
      await playTopicAll();
      expect(
        find.textContaining('Alle Folgen waren schon in „Wiedergabeliste“'),
        findsOneWidget,
      );
      final again = await tester.runAsync(
        () => container.read(playlistRepositoryProvider).entries(playlistId),
      );
      expect(again, hasLength(1));

      // "Mark all as played" for the topic, then it offers the opposite.
      Future<void> openTopicMenu() async {
        await tester.ensureVisible(find.text('Die Wrintheit'));
        await settle(tester);
        await tester.longPress(find.text('Die Wrintheit'));
        await settle(tester);
      }

      await openTopicMenu();
      await tester.tap(find.text('Alle als gespielt markieren'));
      await settle(tester);
      expect(
        find.textContaining('1 Folge als gespielt markieren?'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Markieren'));
      await settle(tester);
      expect(find.text('1 Folge als gespielt markiert'), findsOneWidget);
      // Default "after 5 minutes": it stays in the playlist for now.
      final kept = await tester.runAsync(
        () => container.read(playlistRepositoryProvider).entries(playlistId),
      );
      expect(kept, hasLength(1));
      await openTopicMenu();
      expect(find.text('Alle als ungespielt markieren'), findsOneWidget);
      expect(find.text('Alle als gespielt markieren'), findsNothing);
      // The other topic is untouched.
      await tester.tapAt(const Offset(10, 10)); // close the menu
      await settle(tester);
      await tester.ensureVisible(find.text('Zum Thema'));
      await settle(tester);
      await tester.longPress(find.text('Zum Thema'));
      await settle(tester);
      expect(find.text('Alle als gespielt markieren'), findsOneWidget);

      await disposeApp(tester);
      // The 5-minute clean-up timer of the kept item must not outlive the test.
      await tester.runAsync(handler.dispose);
    },
  );

  testWidgets('chapters and bookmarks in the player', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://example.com/feed'),
    );
    await settle(tester);
    // Longer than both chapters (0:00 and 10:00).
    engine.fakeDuration = const Duration(minutes: 30);
    await tester.tap(find.text('Erste Folge'));
    await settle(tester);
    await tester.tap(find.byType(MiniPlayer));
    await settle(tester);

    // Chapters from the feed.
    expect(find.text('Kapitel 1/2: Begrüßung'), findsOneWidget);
    // They split the seek bar (user choice 2026-12-02, "D1").
    final sliderTheme = tester.widget<SliderTheme>(
      find
          .ancestor(of: find.byType(Slider), matching: find.byType(SliderTheme))
          .first,
    );
    final track = sliderTheme.data.trackShape;
    expect(track, isA<ChapterTrackShape>());
    expect((track! as ChapterTrackShape).startsMs, [0, 600000]);
    // Dragging names time and chapter in a bubble.
    final drag = await tester.startGesture(
      tester.getCenter(find.byType(Slider)),
    );
    await drag.moveBy(const Offset(-5, 0));
    await tester.pump();
    expect(tester.widget<Slider>(find.byType(Slider)).label, contains('·'));
    await drag.cancel();
    await settle(tester);
    expect(tester.widget<Slider>(find.byType(Slider)).label, isNull);
    await handlerSeek(tester, handler, const Duration(minutes: 5));
    await tester.ensureVisible(find.text('Kapitel 1/2: Begrüßung'));
    await tester.tap(find.text('Kapitel 1/2: Begrüßung'));
    await settle(tester);
    // The current chapter (0:00–10:00) shows how much of it is heard.
    expect(find.text('50 %'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.descendant(
        of: find.ancestor(
          of: find.text('Begrüßung'),
          matching: find.byType(ListTile),
        ),
        matching: find.byType(LinearProgressIndicator),
      ),
    );
    expect(bar.value, 0.5);
    // Live, from the same position stream as the player's slider.
    engine.emitPosition(const Duration(minutes: 7, seconds: 30));
    await settle(tester);
    expect(find.text('75 %'), findsOneWidget);
    await tester.tap(find.text('Hauptteil'));
    await settle(tester);
    expect(handler.position, const Duration(minutes: 10));

    // Bookmark with a note.
    await tester.tap(find.byKey(PlayerActionBar.bookmarkKey));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Gute Stelle');
    await tester.tap(find.text('Speichern'));
    await settle(tester);
    expect(find.text('Lesezeichen bei 10:00 gesetzt'), findsOneWidget);
    // The list of the episode's bookmarks opens from a long press on the
    // button (there is no separate "Lesezeichen (n)" button any more).
    expect(find.text('Lesezeichen (1)'), findsNothing);
    await tester.longPress(find.byKey(PlayerActionBar.bookmarkKey));
    await settle(tester);
    expect(find.text('Gute Stelle'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // close the list
    await settle(tester);

    // "Skip" marks a chapter in memory; choosing it later un-skips it.
    await tester.ensureVisible(find.text('Kapitel 2/2: Hauptteil'));
    await tester.tap(find.text('Kapitel 2/2: Hauptteil'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilterChip, 'Skip').first);
    await settle(tester);
    expect(handler.chapterSkips.skippedStarts(handler.currentEpisodeId!), {0});
    await tester.tap(find.text('Begrüßung'));
    await settle(tester);
    expect(
      handler.chapterSkips.skippedStarts(handler.currentEpisodeId!),
      isEmpty,
    );
    expect(handler.position, Duration.zero);

    // Global list in Optionen → tap plays from the bookmark.
    await tester.tap(find.byTooltip('Player schließen'));
    await settle(tester);
    await handlerSeek(tester, handler, Duration.zero);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
    await settle(tester);
    await tester.tap(find.text('Lesezeichen'));
    await settle(tester);
    expect(find.text('Gute Stelle'), findsOneWidget);
    await tester.tap(find.text('Gute Stelle'));
    await settle(tester);
    expect(handler.position, const Duration(minutes: 10));

    await disposeApp(tester);
  });

  testWidgets(
    'the chapter list closes when the next episode starts',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      final first = await tester.runAsync(
        () => db.select(db.episodes).getSingle(),
      );
      await tester.runAsync(
        () => db.batch(
          (b) => b.insert(
            db.episodes,
            EpisodesCompanion.insert(
              podcastId: first!.podcastId,
              guid: 'zwei',
              title: 'Zweite Folge',
              audioUrl: 'https://example.com/zwei.mp3',
              addedAt: DateTime.utc(2026),
            ),
          ),
        ),
      );
      final second = await tester.runAsync(
        () => (db.select(
          db.episodes,
        )..where((e) => e.guid.equals('zwei'))).getSingle(),
      );
      final list = (await tester.runAsync(
        () => db.select(db.playlists).getSingle(),
      ))!.id;
      await tester.runAsync(
        () => db.batch(
          (b) => b.insertAll(db.playlistItems, [
            for (final (i, e) in [first!, second!].indexed)
              PlaylistItemsCompanion.insert(
                playlistId: list,
                episodeId: e.id,
                position: i,
                addedAt: DateTime.utc(2026),
              ),
          ]),
        ),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Playlists'));
      await settle(tester);
      await tester.tap(find.text('Wiedergabeliste'));
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      await tester.tap(find.text('Kapitel 1/2: Begrüßung'));
      await settle(tester);
      expect(find.text('Hauptteil'), findsOneWidget);

      // End of the episode: the next one starts, the old chapters go away.
      engine.complete();
      await settle(tester);
      expect(handler.currentEpisodeId, second!.id);
      expect(find.text('Hauptteil'), findsNothing);
      expect(find.byType(PlayerScreen), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'the chapter list scrolls to the playing chapter and follows it',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      final episode = await tester.runAsync(
        () => db.select(db.episodes).getSingle(),
      );
      // 40 more chapters after the two of the feed: far below the sheet.
      await tester.runAsync(
        () => db.batch(
          (b) => b.insertAll(db.chapters, [
            for (var i = 0; i < 40; i++)
              ChaptersCompanion.insert(
                episodeId: episode!.id,
                startMs: (20 + i) * 60000,
                title: 'Kap $i',
              ),
          ]),
        ),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      engine.emitPosition(const Duration(minutes: 50, seconds: 10));
      await settle(tester);

      final screen = tester.view.physicalSize.height / 3;
      bool onScreen(String title) {
        final y = tester.getCenter(find.text(title)).dy;
        return y > screen * 0.3 && y < screen;
      }

      // Opens on the chapter playing now (Kap 30), not at the top.
      await tester.tap(find.byType(CurrentChapterLine));
      await settle(tester);
      expect(onScreen('Kap 30'), isTrue);
      expect(find.text('Begrüßung').hitTestable(), findsNothing);

      // The next chapters start by themselves: the list follows.
      engine.emitPosition(const Duration(minutes: 58, seconds: 10));
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(onScreen('Kap 38'), isTrue);

      await disposeApp(tester);
    },
  );

  testWidgets('deleting a bookmark asks first', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(NavigationBar)),
    );
    await tester.runAsync(
      () => container
          .read(podcastRepositoryProvider)
          .subscribe('https://example.com/feed'),
    );
    final episode = await tester.runAsync(
      () => db.select(db.episodes).getSingle(),
    );
    await tester.runAsync(
      () => container
          .read(bookmarkRepositoryProvider)
          .add(episode!.id, const Duration(minutes: 3), note: 'Merken'),
    );
    await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
    await settle(tester);
    await tester.tap(find.text('Lesezeichen'));
    await settle(tester);
    expect(find.text('Merken'), findsOneWidget);

    // Cancel: the bookmark stays.
    await tester.tap(find.byTooltip('Löschen'));
    await settle(tester);
    expect(find.text('Lesezeichen löschen?'), findsOneWidget);
    expect(find.text('„Merken“ wirklich löschen?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await settle(tester);
    expect(find.text('Merken'), findsOneWidget);
    expect(find.text('Lesezeichen gelöscht'), findsNothing);

    // Confirm: gone.
    await tester.tap(find.byTooltip('Löschen'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await settle(tester);
    expect(find.text('Merken'), findsNothing);
    expect(find.text('Lesezeichen gelöscht'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets(
    'the player shows the chapter picture while playing, the cover after '
    '2 minutes of pause',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final pictures = Directory.systemTemp.createTempSync('chapter_pics_');
      addTearDown(() => pictures.deleteSync(recursive: true));
      await pumpApp(
        tester,
        overrides: [
          chapterImagesDirectoryProvider.overrideWithValue(
            () async => pictures,
          ),
        ],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      // Chapter 1 (from 0:00) has a picture, chapter 2 (10:00) has none.
      final episode = await tester.runAsync(
        () => db.select(db.episodes).getSingle(),
      );
      await tester.runAsync(() async {
        final store = container.read(chapterImageStoreProvider);
        final reference = await store.save(
          episode!.id,
          0,
          Uint8List.fromList(Id3Builder.pngBytes),
          'png',
        );
        await (db.update(db.chapters)..where((c) => c.startMs.equals(0))).write(
          ChaptersCompanion(imageUrl: Value(reference)),
        );
      });
      await settle(tester);

      // Not played yet (opened from the list: it plays at once).
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      expect(find.byType(ChapterPicture), findsOneWidget);

      // Pause: the picture stays for 2 minutes, then the cover returns.
      await tester.runAsync(handler.pause);
      await tester.pump(const Duration(minutes: 1, seconds: 59));
      expect(find.byType(ChapterPicture), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ChapterPicture), findsNothing);

      // Play again: the picture is back.
      await tester.runAsync(handler.play);
      await settle(tester);
      expect(find.byType(ChapterPicture), findsOneWidget);

      // A chapter without picture: the cover.
      await handlerSeek(tester, handler, const Duration(minutes: 11));
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ChapterPicture), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'the chapter list is reachable before the first chapter starts',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      // The first chapter starts at 5:00 (like WRINT at 18:00).
      await tester.runAsync(
        () => (db.update(db.chapters)..where((c) => c.startMs.equals(0))).write(
          const ChaptersCompanion(startMs: Value(300000)),
        ),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);

      expect(find.text('Kapitel (2)'), findsOneWidget);
      await tester.tap(find.text('Kapitel (2)'));
      await settle(tester);
      expect(find.text('Begrüßung'), findsOneWidget);
      expect(find.text('Hauptteil'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets('the app stays beside the Android buttons (landscape)', (
    tester,
  ) async {
    // 800 x 360 dp with the three-button bar on the left, 48 dp wide.
    tester.view
      ..physicalSize = const Size(2400, 1080)
      ..devicePixelRatio = 3
      ..padding = const FakeViewPadding(left: 144)
      ..viewPadding = const FakeViewPadding(left: 144);
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    expect(tester.getRect(find.byType(NavigationBar)).left, 48);
    expect(tester.getRect(find.byType(AppBar)).left, 48);
    await disposeApp(tester);
  });

  for (final (name, color, expected) in [
    ('light picture → dark texts', const Color(0xFFF2F2F2), 0xFF14141A),
    ('dark picture → light texts', const Color(0xFF101018), 0xFFF5F5F7),
  ]) {
    testWidgets('player backdrop: $name', timeout: timeout, (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final pictures = Directory.systemTemp.createTempSync('backdrop_');
      addTearDown(() => pictures.deleteSync(recursive: true));
      await pumpApp(
        tester,
        overrides: [
          chapterImagesDirectoryProvider.overrideWithValue(
            () async => pictures,
          ),
        ],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      final episode = await tester.runAsync(
        () => db.select(db.episodes).getSingle(),
      );
      // A solid-color PNG as the picture of the first chapter.
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(
          recorder,
        ).drawRect(const Rect.fromLTWH(0, 0, 32, 32), Paint()..color = color);
        final picture = recorder.endRecording();
        final image = await picture.toImage(32, 32);
        picture.dispose();
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        image.dispose();
        final reference = await container
            .read(chapterImageStoreProvider)
            .save(episode!.id, 0, png.buffer.asUint8List(), 'png');
        await (db.update(db.chapters)..where((c) => c.startMs.equals(0))).write(
          ChaptersCompanion(imageUrl: Value(reference)),
        );
      });
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      // The brightness is measured on the decoded picture (real time).
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await settle(tester);

      expect(find.byType(ImageFiltered), findsWidgets);
      // The panel keeps its own text color: plain Text there (the time
      // marks) must not take the picture's color (white on white).
      final timeMark = find.descendant(
        of: find.byType(PlayerScreen),
        matching: find.text('0:00'),
      );
      expect(timeMark, findsWidgets);
      final element = tester.element(timeMark.first);
      expect(
        DefaultTextStyle.of(element).style.color,
        Theme.of(element).textTheme.bodyMedium?.color,
      );
      expect(DefaultTextStyle.of(element).style.color, isNot(Color(expected)));
      final title = tester.widget<Text>(
        find.descendant(
          of: find.byType(PlayerScreen),
          matching: find.text('Erste Folge'),
        ),
      );
      expect(title.style?.color, Color(expected));

      // The description plate is lighter than the picture: white on a light
      // picture (dark texts), the light text color on a dark picture.
      final plate =
          tester
                  .widget<DecoratedBox>(
                    find
                        .ancestor(
                          of: find.byType(EpisodeDescriptionSection),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(
        plate.color,
        expected == 0xFF14141A
            ? Colors.white.withValues(alpha: descriptionPlateLightAlpha)
            : Color(expected).withValues(alpha: 0.12),
      );

      // The chapter list is a plain sheet: it follows the app's light/dark
      // setting, not the picture (white text on a light sheet, 2026-10-19).
      final appOnSurface = Theme.of(
        tester.element(find.byType(NavigationBar, skipOffstage: false)),
      ).colorScheme.onSurface;
      await tester.tap(find.byType(CurrentChapterLine));
      await settle(tester);
      final chapterTitle = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Begrüßung'),
      );
      expect(chapterTitle, findsOneWidget);
      final sheetTheme = Theme.of(tester.element(chapterTitle));
      expect(sheetTheme.colorScheme.onSurface, appOnSurface);
      expect(sheetTheme.colorScheme.onSurface, isNot(Color(expected)));

      await disposeApp(tester);
    });
  }

  testWidgets(
    'podcast page: a long description unfolds with "Weiterlesen" and folds '
    'again',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      final long = List.filled(
        60,
        'Viele Worte über Technik und Kultur.',
      ).join(' ');
      await tester.runAsync(
        () => db
            .update(db.podcasts)
            .write(PodcastsCompanion(description: Value(long))),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);

      Text description() => tester.widget<Text>(find.text(long));
      expect(find.text('Weiterlesen'), findsOneWidget);
      expect(description().maxLines, 4);

      await tester.tap(find.text('Weiterlesen'));
      await settle(tester);
      expect(description().maxLines, isNull);
      expect(find.text('Weiterlesen'), findsNothing);

      // The unfolded text is taller than the screen in the test font.
      await tester.drag(find.byType(ListView).first, const Offset(0, -2500));
      await settle(tester);
      await tester.tap(find.text('Weniger anzeigen'));
      await settle(tester);
      expect(description().maxLines, 4);
      expect(find.text('Weiterlesen'), findsOneWidget);

      // A short description needs no toggle.
      await tester.runAsync(
        () => db
            .update(db.podcasts)
            .write(const PodcastsCompanion(description: Value('Kurz.'))),
      );
      await settle(tester);
      expect(find.text('Kurz.'), findsOneWidget);
      expect(find.text('Weiterlesen'), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets('a status line shows which podcast is being refreshed', (
    tester,
  ) async {
    final progress = StreamController<RefreshProgress?>();
    addTearDown(progress.close);
    await pumpApp(
      tester,
      overrides: [
        refreshProgressProvider.overrideWith((ref) => progress.stream),
      ],
    );
    expect(find.textContaining(' von '), findsNothing);

    progress.add((
      total: 11,
      running: [
        (number: 2, title: 'Freak Show'),
        (number: 3, title: 'Raumzeit'),
        (number: 4, title: 'CRE'),
      ],
    ));
    await settle(tester);
    // One line per podcast being refreshed.
    expect(find.text('2 von 11 · Freak Show'), findsOneWidget);
    expect(find.text('3 von 11 · Raumzeit'), findsOneWidget);
    expect(find.text('4 von 11 · CRE'), findsOneWidget);

    progress.add(null);
    await settle(tester);
    expect(find.text('2 von 11 · Freak Show'), findsNothing);

    await disposeApp(tester);
  });

  testWidgets('marks all episodes up to a date as played', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://example.com/feed'),
    );
    await settle(tester);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
    await settle(tester);
    await tester.tap(find.text('Widget-Podcast'));
    await settle(tester);
    await tester.tap(find.byType(PopupMenuButton<void>));
    await settle(tester);
    await tester.tap(find.text('Als gespielt markieren bis …'));
    await settle(tester);

    // Date picker opens on today; confirm it (the episode is from 2025).
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.textContaining('1 Folge bis einschließlich'), findsOneWidget);
    await tester.tap(find.text('Markieren'));
    await settle(tester);

    expect(find.text('1 Folge als gespielt markiert'), findsOneWidget);
    final episode = await tester.runAsync(
      () => db.select(db.episodes).getSingle(),
    );
    expect(episode!.status, EpisodeStatus.played);
    expect(find.byTooltip('Gespielt'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets(
    'screen titles use the title font, tabs do not',
    timeout: timeout,
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Playlists'));
      await settle(tester);
      String? fontOf(Finder text) =>
          tester.renderObject<RenderParagraph>(text).text.style?.fontFamily;
      expect(
        fontOf(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Playlists'),
          ),
        ),
        AppTheme.titleFontFamily,
      );
      expect(
        fontOf(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Playlists'),
          ),
        ),
        isNot(AppTheme.titleFontFamily),
      );

      await disposeApp(tester);
    },
  );

  testWidgets(
    'status bar icons fit the theme on screens with a background',
    timeout: timeout,
    (tester) async {
      await pumpApp(tester);
      Brightness? icons() => tester
          .widget<AppBar>(find.byType(AppBar).last)
          .systemOverlayStyle
          ?.statusBarIconBrightness;
      // Light mode (default in tests): dark icons on Home and Downloads.
      expect(icons(), Brightness.dark);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Downloads'));
      await settle(tester);
      expect(icons(), Brightness.dark);

      await tester.runAsync(
        () => SettingsRepository(db).set(SettingsKeys.themeMode, 'dark'),
      );
      await settle(tester);
      expect(icons(), Brightness.light);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'without a choice the app uses the wallpaper color, else orange',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      wallpaperColor = const Color(0xFF1565C0); // blue wallpaper
      await pumpApp(tester);
      final primary = Theme.of(tester.element(find.byType(NavigationBar)))
          .colorScheme
          .primary;
      expect(primary.b, greaterThan(primary.r));
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      await openDesign(tester);
      expect(
        find.widgetWithText(ListTile, 'Wie Hintergrundbild'),
        findsOneWidget,
      );
      await disposeApp(tester);

      // Same (unset) choice on a phone without wallpaper colors.
      wallpaperColor = null;
      await pumpApp(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      await openDesign(tester);
      expect(find.widgetWithText(ListTile, 'Orange'), findsOneWidget);
      await disposeApp(tester);
    },
  );

  testWidgets(
    'background search: off by default, every change reaches Android',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 7000)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await settle(tester);
      expect(backgroundSearch.applied, [const BackgroundSearch()]);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      final tile = find.widgetWithText(ListTile, 'Suche im Hintergrund');
      await tester.dragUntilVisible(
        tile,
        find.byType(ListView),
        const Offset(0, -200),
      );
      await settle(tester);
      expect(find.textContaining('Aus: neue Folgen nur'), findsOneWidget);
      await tester.tap(tile);
      await settle(tester);
      expect(find.text('Letzte Suchen'), findsNothing);

      await tester.tap(find.text('Im Hintergrund suchen'));
      await settle(tester);
      expect(backgroundSearch.applied.last, const BackgroundSearch(on: true));
      expect(find.textContaining('Noch keine.'), findsOneWidget);
      // The battery optimisation is on: the way to the system settings.
      await tester.tap(find.textContaining('Akku-Optimierung aktiv'));
      await settle(tester);
      expect(battery.settingsOpened, 1);

      await tester.tap(find.text('Alle 3 Std.'));
      await settle(tester);
      await tester.tap(find.text('Nur im WLAN'));
      await settle(tester);
      expect(
        backgroundSearch.applied.last,
        const BackgroundSearch(on: true, hours: 3, wifiOnly: false),
      );

      // Back in the app after some runs: the list is read again.
      final start = DateTime(2026, 12, 26, 14, 5);
      backgroundSearch.latest = [
        (start: start, outcome: BackgroundRunOutcome.running, duration: null),
        (
          start: start.subtract(const Duration(hours: 3)),
          outcome: BackgroundRunOutcome.ok,
          duration: const Duration(seconds: 12),
        ),
      ];
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(find.text('Fertig nach 12 Sek.'), findsOneWidget);
      expect(find.textContaining('14:05'), findsOneWidget);
      await disposeApp(tester);
    },
  );

  testWidgets(
    'new-episode notification: off by default, asks Android when switched '
    'on, podcasts can be left out',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 7000)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await SettingsRepository(db).set(
          SettingsKeys.backgroundSearch,
          const BackgroundSearch(on: true).encode(),
        );
        for (final title in ['Alpha', 'Beta', 'Nur angesehen']) {
          await db
              .into(db.podcasts)
              .insert(
                PodcastsCompanion.insert(
                  feedUrl: 'https://example.com/$title',
                  title: title,
                  subscribedAt: DateTime(2026),
                  provisional: Value(title == 'Nur angesehen'),
                ),
              );
        }
      });
      await pumpApp(tester);
      await settle(tester);
      GoRouter.of(tester.element(find.byType(NavigationBar)))
          .go(Routes.backgroundSearch);
      await settle(tester);
      final notify = find.widgetWithText(SwitchListTile, 'Neue Folgen melden');
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await settle(tester);
      }

      expect(tester.widget<SwitchListTile>(notify).value, isFalse);
      expect(find.text('Podcasts mit Benachrichtigung'), findsNothing);
      expect(notificationAccess.asked, 0);

      // Refused: stays off, with a way to the Android settings.
      notificationAccess.answer = false;
      await tap(notify);
      expect(tester.widget<SwitchListTile>(notify).value, isFalse);
      await tester.tap(find.widgetWithText(SnackBarAction, 'Einstellungen'));
      await settle(tester);
      expect(notificationAccess.settingsOpened, 1);

      notificationAccess.answer = true;
      await tap(notify);
      expect(
        backgroundSearch.applied.last,
        const BackgroundSearch(on: true, notify: true),
      );
      expect(find.text('Alle'), findsOneWidget);
      expect(
        find.textContaining('Benachrichtigungen sind in Android'),
        findsNothing,
      );

      await tap(find.text('Podcasts mit Benachrichtigung'));
      expect(find.text('Nur angesehen'), findsNothing);
      await tap(find.widgetWithText(SwitchListTile, 'Beta'));
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(find.text('1 von 2'), findsOneWidget);
      await tap(find.text('Podcasts mit Benachrichtigung'));
      await tap(find.widgetWithText(SwitchListTile, 'Alle Podcasts'));
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(find.text('Alle'), findsOneWidget);

      // Blocked in Android meanwhile: seen when the app comes back.
      notificationAccess.allowed = false;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(
        find.textContaining('Benachrichtigungen sind in Android'),
        findsOneWidget,
      );
      await disposeApp(tester);
    },
  );

  testWidgets(
    'Auto-Sleep-Timer: modes, times and refused input',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Future<AutoSleepSchedule> stored() async => AutoSleepSchedule.decode(
        await tester.runAsync<String?>(
          () => SettingsRepository(db).get(SettingsKeys.autoSleep),
        ),
      );
      // The time the "user" picks next, and the title the picker showed.
      late TimeOfDay answer;
      String? pickerTitle;
      Future<void> pickTime(Finder button, int hour, int minute) async {
        answer = TimeOfDay(hour: hour, minute: minute);
        await tester.tap(button);
        await settle(tester);
      }

      await pumpApp(
        tester,
        overrides: [
          timePickerProvider.overrideWithValue((_, _, title) async {
            pickerTitle = title;
            return answer;
          }),
        ],
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      // A fresh app: on, every night 22:00–04:00 (user wish).
      expect(find.widgetWithText(ListTile, 'Ein · 30 Minuten'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, 'Auto-Sleep-Timer'));
      await settle(tester);
      expect(find.text('Von 22:00'), findsOneWidget);
      expect(find.text('Bis 04:00'), findsOneWidget);
      expect(find.text('Länge 6 Std., endet am nächsten Tag'), findsOneWidget);
      expect(find.text('30 Minuten'), findsOneWidget);

      await tester.tap(find.text('Aus'));
      await settle(tester);
      expect((await stored()).mode, AutoSleepMode.off);
      expect(find.text('Von 22:00'), findsNothing);

      await tester.tap(find.text('Ein'));
      await settle(tester);
      expect((await stored()).mode, AutoSleepMode.daily);

      // End = start: refused with a message, the old value stays.
      await pickTime(find.text('Bis 04:00'), 22, 0);
      expect(pickerTitle, 'Ende');
      expect(
        find.textContaining('Beginn und Ende dürfen nicht gleich sein'),
        findsOneWidget,
      );
      expect((await stored()).daily, AutoSleepWindow.standard);
      expect(find.text('Bis 04:00'), findsOneWidget);

      // A valid end is saved and the message goes away.
      await pickTime(find.text('Bis 04:00'), 5, 30);
      expect(find.textContaining('dürfen nicht gleich'), findsNothing);
      expect((await stored()).daily.end, 5 * 60 + 30);
      expect(find.text('Bis 05:30'), findsOneWidget);

      // Per weekday: every day starts with the window chosen under "Ein".
      await tester.tap(find.text('Nach Wochentag'));
      await settle(tester);
      final weekly = await stored();
      expect(weekly.mode, AutoSleepMode.weekdays);
      expect(weekly.weekdays, everyElement(weekly.daily));
      expect(find.widgetWithText(SwitchListTile, 'Montag'), findsOneWidget);

      // Tuesday from 02:00 would overlap Monday night (until 05:30).
      final tuesdayFrom = find.descendant(
        of: find.byKey(const ValueKey('auto-sleep-day-1')),
        matching: find.text('Von 22:00'),
      );
      await tester.dragUntilVisible(
        tuesdayFrom,
        find.byType(ListView),
        const Offset(0, -100),
      );
      await settle(tester);
      await pickTime(tuesdayFrom, 2, 0);
      expect(
        find.text(
          'Überschneidet sich mit Montag (22:00–05:30). '
          'Die Änderung wurde nicht übernommen.',
        ),
        findsOneWidget,
      );
      expect((await stored()).weekdays[1], weekly.weekdays[1]);

      // With Monday off it is fine – and Monday cannot be switched on again.
      await tester.dragUntilVisible(
        find.widgetWithText(SwitchListTile, 'Montag'),
        find.byType(ListView),
        const Offset(0, 100),
      );
      await settle(tester);
      await tester.tap(find.widgetWithText(SwitchListTile, 'Montag'));
      await settle(tester);
      expect((await stored()).weekdays.first.enabled, isFalse);
      expect((await stored()).weekdays[1].enabled, isTrue);
      await pickTime(tuesdayFrom, 2, 0);
      expect((await stored()).weekdays[1].start, 2 * 60);
      expect(find.text('Länge 3 Std. 30 Min.'), findsOneWidget);

      await tester.tap(find.widgetWithText(SwitchListTile, 'Montag'));
      await settle(tester);
      expect(
        find.text(
          'Überschneidet sich mit Dienstag (02:00–05:30). '
          'Die Änderung wurde nicht übernommen.',
        ),
        findsOneWidget,
      );
      expect((await stored()).weekdays.first.enabled, isFalse);
      await disposeApp(tester);
    },
  );

  testWidgets(
    'Auto-Sleep-Timer: info box with "Abbrechen" at night',
    timeout: timeout,
    (tester) async {
      clock = DateTime(2026, 11, 12, 23);
      final episodeId = await tester.runAsync(() async {
        final podcastId = await db
            .into(db.podcasts)
            .insert(
              PodcastsCompanion.insert(
                feedUrl: 'https://example.com/nacht',
                title: 'Nachtpodcast',
                subscribedAt: DateTime(2026),
              ),
            );
        return db
            .into(db.episodes)
            .insert(
              EpisodesCompanion.insert(
                podcastId: podcastId,
                guid: 'n',
                title: 'Gute Nacht',
                audioUrl: 'https://example.com/n.mp3',
                addedAt: DateTime(2026),
              ),
            );
      });
      await pumpApp(tester);
      // Like a tap on the episode in the app (the handler's work needs the
      // test's frames, so it is not awaited here).
      unawaited(handler.playEpisode(episodeId!, fromApp: true));
      await settle(tester);
      expect(
        find.text('Sleep-Timer automatisch gestartet: 30 Minuten'),
        findsOneWidget,
      );
      expect(handler.sleepTimerState.isActive, isTrue);
      await tester.tap(find.widgetWithText(SnackBarAction, 'Abbrechen'));
      await settle(tester);
      expect(handler.sleepTimerState.isActive, isFalse);
      await disposeApp(tester);
    },
  );

  testWidgets(
    'the app color can be chosen, also from the wallpaper',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Color primary() =>
          Theme.of(tester.element(find.byType(NavigationBar)))
              .colorScheme
              .primary;
      Future<void> choose(String name) async {
        await tester.tap(find.text('App-Farbe'));
        await settle(tester);
        await tester.tap(find.byTooltip(name));
        await settle(tester);
      }

      // No wallpaper colors (Android < 12): only the 8 presets.
      await pumpApp(tester);
      final orange = primary();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      await openDesign(tester);
      await tester.tap(find.text('App-Farbe'));
      await settle(tester);
      for (final name in [
        'Orange',
        'Rot',
        'Pink',
        'Lila',
        'Blau',
        'Petrol',
        'Grün',
        'Braun',
      ]) {
        expect(find.byTooltip(name), findsOneWidget, reason: name);
      }
      expect(find.byTooltip('Wie Hintergrundbild'), findsNothing);
      // The default "wallpaper" shows as what it is here: orange.
      expect(
        find.descendant(
          of: find.byTooltip('Orange'),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Blau'));
      await settle(tester);
      final blue = primary();
      expect(blue, isNot(orange));
      expect(blue.b, greaterThan(blue.r));
      expect(
        await tester.runAsync(
          () => SettingsRepository(db).get(SettingsKeys.appColor),
        ),
        'blue',
      );
      await disposeApp(tester);

      // Android 12+ with a green wallpaper: the extra option uses it.
      wallpaperColor = const Color(0xFF2E7D32);
      await pumpApp(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      await openDesign(tester);
      await choose('Wie Hintergrundbild');
      expect(find.text('Wie Hintergrundbild'), findsOneWidget);
      final fromWallpaper = primary();
      expect(fromWallpaper.g, greaterThan(fromWallpaper.r));
      expect(fromWallpaper.g, greaterThan(fromWallpaper.b));

      await disposeApp(tester);
    },
  );

  testWidgets('dark mode can be chosen in Optionen', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    ThemeMode mode() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;
    expect(mode(), ThemeMode.system);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
    await settle(tester);
    await openDesign(tester);
    await tester.tap(find.text('Dunkel'));
    await settle(tester);
    expect(mode(), ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.byType(NavigationBar))).brightness,
      Brightness.dark,
    );

    // Back in Optionen (the Design page is a sub page); the backup section is
    // further down – scroll there like a user.
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Backup erstellen'), 300);
    await settle(tester);
    expect(find.text('Backup erstellen'), findsOneWidget);
    expect(find.text('Abos als OPML exportieren'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('Optionen → Design holds mode, app color and panel designs', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
    await settle(tester);
    // Moved out of Optionen: only the "Design" entry (and the language) stay.
    expect(find.widgetWithText(ListTile, 'Design'), findsOneWidget);
    expect(find.text('Dunkel'), findsNothing);
    expect(find.text('App-Farbe'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Sprache'), findsOneWidget);

    await openDesign(tester);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('Hell'), findsOneWidget);
    expect(find.text('Dunkel'), findsOneWidget);
    expect(find.text('App-Farbe'), findsOneWidget);
    expect(find.text('Bedienfeld im Player'), findsOneWidget);
    for (final name in [
      'Schlicht',
      'Sternenhimmel',
      'Nordlicht',
      'Wellen',
      'Kristall',
      'Camouflage',
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    // Nothing chosen: the plain panel, as before.
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('panel-design-plain')),
        matching: find.text('Schlicht'),
      ),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets(
    'the panel design can be chosen, is stored and shown in the player',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Future<String?> stored() => tester.runAsync<String?>(
        () => SettingsRepository(db).get(SettingsKeys.panelDesign),
      );
      Iterable<PanelDesign> painted() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((p) => p.painter)
          .whereType<PanelDesignPainter>()
          .map((p) => p.design);

      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);

      // Choose "Sternenhimmel" in Optionen → Design.
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      await openDesign(tester);
      await tester.tap(find.byKey(const ValueKey('panel-design-stars')));
      await settle(tester);
      expect(await stored(), 'stars');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('panel-design-stars')),
          matching: find.byIcon(Icons.check_circle),
        ),
        findsOneWidget,
      );
      // The choices are previews painted with the current colors.
      expect(
        painted(),
        containsAll([
          PanelDesign.stars,
          PanelDesign.aurora,
          PanelDesign.waves,
          PanelDesign.facets,
          PanelDesign.camouflage,
        ]),
      );

      // The player's control panel wears it.
      await tester.tap(find.widgetWithText(NavigationDestination, 'Start'));
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byType(PlayerScreen),
          matching: find.byType(PanelBackground),
        ),
        findsOneWidget,
      );
      expect(painted(), [PanelDesign.stars]);

      // Back to "Schlicht": no pattern behind the controls any more.
      await tester.runAsync(
        () => SettingsRepository(db).set(SettingsKeys.panelDesign, 'plain'),
      );
      await settle(tester);
      expect(painted(), isEmpty);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'Design: control panel color from the cover (user choice 2026-12-02)',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Future<String?> stored() => tester
          .runAsync(() => SettingsRepository(db).get(SettingsKeys.panelColor))
          .then((v) => v);

      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      // Default (nothing stored) = cover color. A cover that cannot be read
      // (no network in tests) keeps the app color – the player opens
      // normally.
      expect(await stored(), isNull);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Start'));
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      ColorScheme scheme(Finder f) =>
          Theme.of(tester.element(f.first)).colorScheme;
      expect(
        scheme(find.byType(PanelBackground)).primary,
        scheme(find.byType(PlayerScreen)).primary,
      );
      await tester.binding.handlePopRoute(); // close the player
      await settle(tester);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      await openDesign(tester);
      final cover = find.text('Aus dem Cover');
      await tester.scrollUntilVisible(cover, 200);
      await settle(tester);
      // "App-Farbe" is also the heading of the app color section above.
      await tester.tap(find.text('App-Farbe').last);
      await settle(tester);
      expect(await stored(), 'app');

      await tester.tap(cover);
      await settle(tester);
      expect(await stored(), isNull);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'player: tapping the podcast name opens its page (user wish 2026-12-02)',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(PlayerScreen),
          matching: find.text('Widget-Podcast'),
        ),
      );
      await settle(tester);
      expect(find.byType(PlayerScreen), findsNothing);
      expect(find.byType(PodcastDetailScreen), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'podcast page: pulling down also starts due auto-downloads',
    timeout: timeout,
    (tester) async {
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      final id = (await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      ))!;
      await settle(tester);
      await tester.runAsync(
        () => db
            .update(db.podcasts)
            .write(
              const PodcastsCompanion(
                autoDownloadMode: Value(AutoDownloadMode.always),
              ),
            ),
      );
      container.read(routerProvider).go(Routes.podcast(id));
      await settle(tester);
      expect(find.byType(PodcastDetailScreen), findsOneWidget);
      expect(downloadEngine.active, isEmpty);

      await tester.fling(
        find.descendant(
          of: find.byType(PodcastDetailScreen),
          matching: find.byType(ListView),
        ),
        const Offset(0, 400),
        1000,
      );
      await settle(tester);
      await settle(tester);
      expect(downloadEngine.active, isNotEmpty);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'player description shows hosts and guests (podcast:person, I11)',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      final episode = (await tester.runAsync(
        () => (db.select(
          db.episodes,
        )..where((e) => e.title.equals('Erste Folge'))).getSingle(),
      ))!;
      Future<void> person(int position, String name, String role, {int? of}) =>
          tester
              .runAsync(
                () => db
                    .into(db.people)
                    .insert(
                      PeopleCompanion.insert(
                        podcastId: episode.podcastId,
                        episodeId: Value(of),
                        position: position,
                        name: name,
                        role: role,
                      ),
                    ),
              )
              .then((_) {});
      await person(0, 'Moderatorin Muster', 'host');
      await person(0, 'Anna Beispiel', 'guest', of: episode.id);
      await person(1, 'Technik Team', 'audio engineer', of: episode.id);
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      final section = find.text('Beschreibung');
      await tester.ensureVisible(section);
      await settle(tester);
      await tester.tap(section);
      await settle(tester);

      // The episode's own people replace the podcast's host.
      expect(find.text('Anna Beispiel'), findsOneWidget);
      expect(find.text('Gast'), findsOneWidget);
      expect(find.text('AB'), findsOneWidget); // no photo: initials
      expect(find.text('Technik Team'), findsOneWidget);
      expect(find.text('audio engineer'), findsNothing); // untranslated role
      expect(find.text('Moderatorin Muster'), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'the control panel wears the cover color when chosen',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // The test feed has no cover (and covers cannot load in tests): the
      // color the cover would give comes from the override.
      const teal = Color(0xFF00897B);
      await pumpApp(
        tester,
        overrides: [panelSeedProvider.overrideWith((ref) async => teal)],
      );
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      ColorScheme scheme(Finder f) =>
          Theme.of(tester.element(f.first)).colorScheme;
      final app = scheme(find.byType(PlayerScreen));
      final panel = scheme(find.byType(PanelBackground));
      expect(
        panel.primary,
        ColorScheme.fromSeed(
          seedColor: teal,
          brightness: app.brightness,
        ).primary,
      );
      expect(panel.primary, isNot(app.primary));
      // Only the panel: the rest of the player keeps the app colors.
      expect(scheme(find.byType(AppBar)).primary, isNot(panel.primary));

      await disposeApp(tester);
    },
  );

  testWidgets(
    'first start asks for the language; Optionen can change it',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Future<String?> stored() => tester.runAsync<String?>(
        () => SettingsRepository(db).get(SettingsKeys.language),
      );

      // Nothing chosen yet: the picker comes first, in the device language
      // (English in tests), and the app behind it is not shown.
      await pumpApp(tester, language: null);
      expect(find.text('Choose language'), findsOneWidget);
      expect(
        find.text('Welcome to the Podcatcher “AA-AuralListen”'),
        findsOneWidget,
      );
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.text('Deutsch'));
      await settle(tester);
      expect(await stored(), 'de');
      expect(find.text('Choose language'), findsNothing);
      expect(
        find.widgetWithText(NavigationDestination, 'Optionen'),
        findsOneWidget,
      );

      // Optionen → Sprache → English switches the whole app at once.
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      await tester.tap(find.text('Sprache'));
      await settle(tester);
      await tester.tap(find.text('English'));
      await settle(tester);
      expect(await stored(), 'en');
      expect(find.text('Language'), findsOneWidget);
      expect(
        find.widgetWithText(NavigationDestination, 'Settings'),
        findsOneWidget,
      );
      expect(
        find.text('Light/dark, app color, player controls'),
        findsOneWidget,
      );

      // … and to French.
      await tester.tap(find.text('Language'));
      await settle(tester);
      await tester.tap(find.text('Français'));
      await settle(tester);
      expect(await stored(), 'fr');
      expect(find.text('Langue'), findsOneWidget);
      expect(
        find.widgetWithText(NavigationDestination, 'Options'),
        findsOneWidget,
      );

      await disposeApp(tester);
    },
  );

  testWidgets(
    'the language picker speaks German on a German device',
    timeout: timeout,
    (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await pumpApp(tester, language: null);
      expect(find.text('Sprache wählen'), findsOneWidget);
      expect(
        find.text('Willkommen beim Podcatcher „AA-AuralListen“'),
        findsOneWidget,
      );
      expect(find.text('Choose language'), findsNothing);

      await disposeApp(tester);
    },
  );

  for (final (device, title) in [
    (const Locale('fr', 'BE'), 'Choisir la langue'),
    (const Locale('es', 'MX'), 'Elige el idioma'),
    (const Locale('pt', 'BR'), 'Escolha o idioma'),
    (const Locale('ru', 'RU'), 'Выберите язык'),
    (const Locale('it', 'IT'), 'Scegli la lingua'),
  ]) {
    testWidgets(
      'the language picker speaks the language of a $device device',
      timeout: timeout,
      (tester) async {
        tester.platformDispatcher.localesTestValue = [device];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);

        await pumpApp(tester, language: null);
        expect(find.text(title), findsOneWidget);
        for (final name in [
          'Français',
          'Español',
          'Português',
          'Русский',
          'Italiano',
        ]) {
          expect(find.text(name), findsOneWidget);
        }

        await disposeApp(tester);
      },
    );
  }

  group('after an update, a new language matching the phone', () {
    Future<String?> stored(WidgetTester tester, String key) =>
        tester.runAsync<String?>(() => SettingsRepository(db).get(key));

    testWidgets('is offered once, in that language', timeout: timeout, (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = const [Locale('ru', 'RU')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      // 1.3.5 user: English chosen, no list of seen languages yet.
      await pumpApp(tester, language: 'en');
      expect(find.text('Теперь и на русском'), findsOneWidget);
      await tester.tap(find.text('Переключить'));
      await settle(tester);
      expect(await stored(tester, SettingsKeys.language), 'ru');
      expect(
        await stored(tester, SettingsKeys.knownLanguages),
        AppLanguage.allNames,
      );
      expect(
        find.widgetWithText(NavigationDestination, 'Настройки'),
        findsOneWidget,
      );
      await disposeApp(tester);
    });

    testWidgets(
      '"not now" keeps the language and asks no more',
      timeout: timeout,
      (tester) async {
        tester.platformDispatcher.localesTestValue = const [Locale('ru', 'RU')];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);

        await pumpApp(tester, language: 'en');
        await tester.tap(find.text('Не сейчас'));
        await settle(tester);
        expect(await stored(tester, SettingsKeys.language), 'en');
        expect(find.text('Теперь и на русском'), findsNothing);
        expect(
          await stored(tester, SettingsKeys.knownLanguages),
          AppLanguage.allNames,
        );
        await disposeApp(tester);

        await pumpApp(tester, language: 'en');
        expect(find.text('Теперь и на русском'), findsNothing);
        await disposeApp(tester);
      },
    );

    testWidgets(
      'a language that existed before is not offered',
      timeout: timeout,
      (tester) async {
        tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);

        await pumpApp(tester, language: 'en');
        expect(find.text('Jetzt auch auf Deutsch'), findsNothing);
        await disposeApp(tester);
      },
    );
  });

  testWidgets('feed address can be changed after a move', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://example.com/feed'),
    );
    await settle(tester);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
    await settle(tester);
    await tester.tap(find.text('Widget-Podcast'));
    await settle(tester);
    await tester.tap(find.byType(PopupMenuButton<void>));
    await settle(tester);
    await tester.tap(find.text('Podcast-Einstellungen'));
    await settle(tester);
    await tester.ensureVisible(find.text('Feed-Adresse ändern'));
    await settle(tester);
    await tester.tap(find.text('Feed-Adresse ändern'));
    await settle(tester);

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'example.com/neu',
    );
    await tester.tap(find.text('Übernehmen'));
    await settle(tester);

    expect(find.text('Feed-Adresse geändert.'), findsOneWidget);
    final podcast = await tester.runAsync(
      () => db.select(db.podcasts).getSingle(),
    );
    expect(podcast!.feedUrl, 'https://example.com/neu');

    await disposeApp(tester);
  });

  testWidgets(
    'battery: status in Optionen, button opens the app settings',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);

      // Playing never asks for the exemption by itself.
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      expect(battery.settingsOpened, 0);

      // Optionen shows the status; tapping opens the app's system settings.
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      // Further down since the playlist and Auto-Sleep-Timer settings sit
      // above it.
      await tester.dragUntilVisible(
        find.text('Hintergrund-Wiedergabe'),
        find.byType(ListView),
        const Offset(0, -200),
      );
      await settle(tester);
      expect(find.textContaining('Akku-Optimierung aktiv'), findsOneWidget);
      await tester.tap(find.text('Hintergrund-Wiedergabe'));
      await settle(tester);
      expect(battery.settingsOpened, 1);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'subscription tiles show unplayed episodes, 99+ above 99',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final podcastId = await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      final episodes = await tester.runAsync(
        () => db.select(db.episodes).get(),
      );
      expect(find.widgetWithText(Badge, '${episodes!.length}'), findsOneWidget);

      await tester.runAsync(
        () => db.batch(
          (b) => b.insertAll(db.episodes, [
            for (var i = 0; i < 120; i++)
              EpisodesCompanion.insert(
                podcastId: podcastId!,
                guid: 'extra-$i',
                title: 'Extra $i',
                audioUrl: 'https://example.com/extra-$i.mp3',
                addedAt: DateTime.utc(2026, 9, 28),
              ),
          ]),
        ),
      );
      await settle(tester);
      expect(find.widgetWithText(Badge, '99+'), findsOneWidget);

      // All played: the badge disappears.
      await tester.runAsync(
        () => db
            .update(db.episodes)
            .write(
              const EpisodesCompanion(status: Value(EpisodeStatus.played)),
            ),
      );
      await settle(tester);
      expect(find.byType(Badge), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets('played episodes are shown half transparent', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://example.com/feed'),
    );
    await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
    await settle(tester);
    await tester.tap(find.text('Widget-Podcast'));
    await settle(tester);

    double? opacityOf(Finder finder) {
      final opacity = find.ancestor(of: finder, matching: find.byType(Opacity));
      return opacity.evaluate().isEmpty
          ? null
          : tester.widget<Opacity>(opacity.first).opacity;
    }

    expect(opacityOf(find.text('Erste Folge')), isNull);

    await tester.runAsync(
      () => db
          .update(db.episodes)
          .write(const EpisodesCompanion(status: Value(EpisodeStatus.played))),
    );
    await settle(tester);
    expect(opacityOf(find.text('Erste Folge')), 0.5);
    // The check mark itself stays fully visible.
    expect(opacityOf(find.byTooltip('Gespielt')), isNull);

    await disposeApp(tester);
  });

  testWidgets(
    'an episode that cannot be loaded shows an info box',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);

      engine.failLoads = true;
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      expect(
        find.text(
          'Die Folge konnte nicht geladen werden. '
          'Bitte Internetverbindung prüfen.',
        ),
        findsOneWidget,
      );
      expect(handler.playbackState.value.playing, isFalse);

      // The same problem again (second tap): the info box shows again.
      await tester.pump(const Duration(seconds: 8)); // first box is gone
      await settle(tester);
      expect(find.textContaining('nicht geladen werden'), findsNothing);
      await tester.tap(find.text('Erste Folge').first); // the list entry
      await settle(tester);
      expect(find.textContaining('nicht geladen werden'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'the player shows a "downloaded" mark for downloaded episodes',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.runAsync(handler.pause);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      final inPlayer = find.descendant(
        of: find.byType(PlayerScreen),
        matching: find.byTooltip('Heruntergeladen'),
      );
      expect(inPlayer, findsNothing, reason: 'streamed');

      // Download it while the player is open: the mark appears once done.
      await tester.runAsync(
        () =>
            ProviderScope.containerOf(tester.element(find.byType(PlayerScreen)))
                .read(downloadServiceProvider)
                .download(handler.currentEpisodeId!),
      );
      await settle(tester);
      expect(inPlayer, findsNothing, reason: 'still running');
      final id = downloadEngine.active.keys.single;
      await tester.runAsync(() => downloadEngine.finish(id, bytes: 2048));
      await settle(tester);
      expect(inPlayer, findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'sleep timer is chosen next to "Lesezeichen setzen"',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize =
            const Size(3600, 2340) // wide: labelled buttons
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.runAsync(handler.pause);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);

      await tester.ensureVisible(find.text('Sleep-Timer'));
      await tester.tap(find.text('Sleep-Timer'));
      await settle(tester);
      for (final option in [
        'Aus',
        '5 Minuten',
        '15 Minuten',
        '30 Minuten',
        '60 Minuten',
        // The episode has chapters (user choice 2026-12-02).
        'Bis Ende des Kapitels',
        'Bis Ende der Folge',
      ]) {
        expect(find.text(option), findsOneWidget);
      }
      await tester.tap(find.text('Bis Ende des Kapitels'));
      await settle(tester);
      expect(handler.sleepTimerState.timer, isA<SleepTimerAtChapterEnd>());
      // The test handler reads no chapters: no countdown yet.
      expect(find.text('Bis Kapitelende'), findsOneWidget);
      await tester.tap(find.text('Bis Kapitelende'));
      await settle(tester);
      await tester.tap(find.text('15 Minuten'));
      await settle(tester);
      // Paused: the countdown waits.
      expect(find.text('noch 15:00'), findsOneWidget);

      await tester.tap(find.text('noch 15:00'));
      await settle(tester);
      await tester.tap(find.text('Bis Ende der Folge'));
      await settle(tester);
      expect(find.text('Bis Folgenende'), findsOneWidget);

      // Own number of minutes: 1 to 3600.
      await tester.tap(find.text('Bis Folgenende'));
      await settle(tester);
      await tester.tap(find.text('Eigene Zeit…'));
      await settle(tester);
      FilledButton start() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Starten'),
      );
      for (final invalid in ['0', '3601']) {
        await tester.enterText(find.byType(TextField), invalid);
        await settle(tester);
        expect(start().onPressed, isNull, reason: invalid);
        expect(find.text('1 bis 3600 Minuten'), findsNWidgets(1));
      }
      await tester.enterText(find.byType(TextField), '45');
      await settle(tester);
      await tester.tap(find.text('Starten'));
      await settle(tester);
      expect(find.text('noch 45:00'), findsOneWidget);

      await tester.tap(find.text('noch 45:00'));
      await settle(tester);
      expect(find.text('Eigene Zeit: 45 Minuten'), findsOneWidget);
      await tester.tap(find.text('Eigene Zeit: 45 Minuten'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), '3600');
      await settle(tester);
      await tester.tap(find.text('Starten'));
      await settle(tester);
      expect(find.text('noch 60:00:00'), findsOneWidget);

      await tester.tap(find.text('noch 60:00:00'));
      await settle(tester);
      await tester.tap(find.text('Aus'));
      await settle(tester);
      expect(find.text('Sleep-Timer'), findsOneWidget);
      expect(handler.sleepTimerState.isActive, isFalse);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'time display keeps running when a seek never completes',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);

      // Offline after a player error: just_audio never confirms the seek.
      engine.hangSeeks = true;
      await tester.drag(find.byType(Slider), const Offset(200, 0));
      await settle(tester);

      // Playback goes on (network back): the display must follow.
      engine.emitPosition(const Duration(minutes: 7, seconds: 5));
      await settle(tester);
      expect(find.text('7:05'), findsOneWidget);
      engine.emitPosition(const Duration(minutes: 7, seconds: 9));
      await settle(tester);
      expect(find.text('7:09'), findsOneWidget);

      engine.hangSeeks = false;
      await disposeApp(tester);
    },
  );

  testWidgets(
    'playlist mark follows adding to and removing from playlists',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      final playlists = container.read(playlistRepositoryProvider);
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      final first = await tester.runAsync(() => playlists.create('Eins'));
      final second = await tester.runAsync(() => playlists.create('Zwei'));
      final episode = await tester.runAsync(
        () => (db.select(
          db.episodes,
        )..where((e) => e.title.equals('Erste Folge'))).getSingle(),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);

      final mark = find.byTooltip('In einer Playlist');
      expect(mark, findsNothing);

      await tester.runAsync(() => playlists.add(first!, episode!.id));
      await tester.runAsync(() => playlists.add(second!, episode!.id));
      await settle(tester);
      // One mark for the episode, however many playlists contain it.
      expect(mark, findsOneWidget);

      await tester.runAsync(() => playlists.remove(first!, episode!.id));
      await settle(tester);
      expect(mark, findsOneWidget);

      await tester.runAsync(() => playlists.remove(second!, episode!.id));
      await settle(tester);
      expect(mark, findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'show notes in the episode menu and in the player',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await tester.runAsync(() async {
        final episode = await db.select(db.episodes).getSingle();
        await db
            .into(db.episodeNotes)
            .insert(
              EpisodeNotesCompanion.insert(
                episodeId: Value(episode.id),
                notes:
                    'Darin: Testthemen \uE000Mehr\uE001https://example.com/x\uE002'
                    ' – ab 0:30 spannend, ab 1:15 noch mehr',
              ),
            );
      });
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);

      await tester.longPress(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.text('Beschreibung'));
      await settle(tester);
      final notes = find.textContaining(
        'Darin: Testthemen',
        findRichText: true,
      );
      expect(notes, findsOneWidget);
      // The link shows only its text, not the address.
      expect(
        find.textContaining('example.com', findRichText: true),
        findsNothing,
      );
      // A time in the notes plays the episode from there (user wish
      // 2026-12-02) and closes the sheet.
      final handler = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      ).read(audioHandlerProvider);
      tapNotesSpan(tester, '0:30');
      await settle(tester);
      expect(notes, findsNothing);
      expect(handler.position, const Duration(seconds: 30));

      // The episode plays now: the mini player is there.
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      // Collapsed at first; the text appears when opened.
      expect(notes, findsNothing);
      await tester.ensureVisible(find.text('Beschreibung'));
      await tester.tap(find.text('Beschreibung'));
      await settle(tester);
      expect(notes, findsOneWidget);
      // On top: number as on the cover (own count: 1) and the date.
      expect(find.text('Folge 1 · 10. Juni 2025'), findsOneWidget);
      // The link is drawn blue and underlined in the same blue.
      final rich = tester.widget<RichText>(
        find
            .descendant(
              of: find.byType(NotesText),
              matching: find.byType(RichText),
            )
            .first,
      );
      TextSpan? link;
      rich.text.visitChildren((span) {
        if (span is TextSpan && span.text == 'Mehr') link = span;
        return true;
      });
      expect(link?.style?.color, linkBlueOnLight);
      expect(link?.style?.decorationColor, linkBlueOnLight);
      expect(link?.style?.decoration, TextDecoration.underline);
      // In the player a time jumps within the episode.
      tapNotesSpan(tester, '1:15');
      await settle(tester);
      expect(handler.position, const Duration(minutes: 1, seconds: 15));

      await disposeApp(tester);
    },
  );

  testWidgets(
    'started elsewhere: the playlist is only offered until tapped',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      final playlists = container.read(playlistRepositoryProvider);
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      final list = await tester.runAsync(() => playlists.create('Unterwegs'));
      final first = await tester.runAsync(
        () => db.select(db.episodes).getSingle(),
      );
      // Older episodes first in the playlist, so the jump has to scroll.
      // One batch each: many single awaits in runAsync hang the test.
      await tester.runAsync(
        () => db.batch(
          (b) => b.insertAll(db.episodes, [
            for (var i = 0; i < 25; i++)
              EpisodesCompanion.insert(
                podcastId: first!.podcastId,
                guid: 'alt-$i',
                title: 'Alte Folge $i',
                audioUrl: 'https://example.com/alt-$i.mp3',
                pubDate: Value(DateTime.utc(2020, 1, 1 + i)),
                addedAt: DateTime.utc(2026),
              ),
          ]),
        ),
      );
      final older = await tester.runAsync(
        () =>
            (db.select(db.episodes)
                  ..where((e) => e.guid.like('alt-%'))
                  ..orderBy([(e) => OrderingTerm.asc(e.pubDate)]))
                .get(),
      );
      await tester.runAsync(
        () => db.batch(
          (b) => b.insertAll(db.playlistItems, [
            for (final (i, e) in [...older!, first!].indexed)
              PlaylistItemsCompanion.insert(
                playlistId: list!,
                episodeId: e.id,
                position: i,
                addedAt: DateTime.utc(2026),
              ),
          ]),
        ),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);

      final row = find.text('Aus Playlist „Unterwegs“');
      Finder dimmed() => find.ancestor(
        of: row,
        matching: find.byWidgetPredicate(
          (w) => w is Opacity && w.opacity == 0.5,
        ),
      );
      expect(row, findsOneWidget);
      expect(dimmed(), findsOneWidget);
      expect(handler.activePlaylistId, isNull);

      await tester.tap(row);
      await settle(tester);
      expect(dimmed(), findsNothing);
      expect(handler.activePlaylistId, list);
      expect(find.text('Playlist „Unterwegs“ ist aktiviert'), findsOneWidget);

      // ⏮ ⏭ follow the active playlist: last entry → only ⏮ (2026-10-06).
      IconButton button(String tooltip) => tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip(tooltip),
          matching: find.byType(IconButton),
        ),
      );
      expect(button('Vorherige Folge').onPressed, isNotNull);
      expect(button('Nächste Folge').onPressed, isNull);

      // Active: the playlist symbol closes the player and shows the
      // playlist, scrolled to this episode (user wish 2026-10-06).
      await tester.ensureVisible(find.byTooltip('Playlist öffnen'));
      await tester.tap(find.byTooltip('Playlist öffnen'));
      await settle(tester);
      expect(find.byType(PlayerScreen), findsNothing);
      expect(find.text('Unterwegs'), findsOneWidget); // app bar
      // (The mini player shows the title too.)
      final target = find.descendant(
        of: find.byType(PlaylistScreen),
        matching: find.text('Erste Folge'),
      );
      expect(target, findsOneWidget);
      // Fully visible above the mini player (as the last entry it cannot
      // move further up than the end of the list allows).
      final rect = tester.getRect(target);
      expect(rect.top, greaterThan(0));
      expect(
        rect.bottom,
        lessThan(tester.getRect(find.byType(MiniPlayer)).top),
      );
      expect(find.text('Alte Folge 0'), findsNothing); // scrolled away

      await disposeApp(tester);
    },
  );

  testWidgets(
    'player: same visible gap between the control blocks',
    timeout: timeout,
    (tester) async {
      // Wide enough for the labelled buttons in the test font.
      tester.view
        ..physicalSize = const Size(3600, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);

      /// The visible pill of a text button (without its tap-target padding).
      Rect pill(String label) => tester.getRect(
        find
            .descendant(
              of: find.widgetWithText(TextButton, label),
              matching: find.byType(Material),
            )
            .first,
      );
      final play = tester.getRect(find.byType(PlayPauseButton).last);
      final bookmark = pill('Lesezeichen setzen');
      final chapter = pill('Kapitel 1/2: Begrüßung');
      final description = tester.getRect(
        find.byType(EpisodeDescriptionSection),
      );
      // Pinned below: play row → button row; scrolling above: chapter
      // button → description. The same visible gap (16) each time.
      expect(bookmark.top - play.bottom, 16);
      expect(description.top - chapter.bottom, 16);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'video episode: camera in the list, picture in the player, full screen',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final video = FakeVideoOutput();
      addTearDown(video.dispose);
      await pumpApp(
        tester,
        overrides: [videoOutputProvider.overrideWithValue(video)],
      );
      await tester.runAsync(
        () =>
            ProviderScope.containerOf(
                  tester.element(find.byType(NavigationBar)),
                )
                .read(podcastRepositoryProvider)
                .subscribe('https://video.example.com/feed'),
      );
      await settle(tester);

      // The camera marks only the video episode.
      final camera = find.byIcon(Icons.videocam_outlined);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Folge mit Bild'),
          matching: camera,
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Folge ohne Bild'),
          matching: camera,
        ),
        findsNothing,
      );

      await tester.tap(find.text('Folge mit Bild'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      // Not known yet whether the file has a picture: the cover.
      expect(find.byType(PlayerCover), findsOneWidget);
      expect(video.users, 0);

      // The player reports a 16:9 picture: as wide as the screen allows.
      video.format.value = const VideoFormat(width: 1280, height: 720);
      await tester.pump();
      expect(find.byType(PlayerCover), findsNothing);
      expect(video.users, 1);
      final box = tester.getSize(find.byType(VideoPicture));
      expect(box.width / box.height, closeTo(16 / 9, 0.01));
      expect(find.byType(Texture), findsNothing); // cover until a picture
      video.picture.value = 3;
      await tester.pump();
      expect(find.byType(Texture), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Vollbild'));
      await settle(tester);
      expect(find.byType(VideoFullscreenScreen), findsOneWidget);
      expect(video.users, 2); // one texture, shown twice
      expect(find.byTooltip('Vollbild beenden'), findsOneWidget);
      // The controls hide while playing, a tap brings them back.
      await tester.pump(videoControlsHideDelay);
      await tester.pump();
      expect(find.byTooltip('Vollbild beenden'), findsNothing);
      await tester.tapAt(const Offset(100, 100));
      await tester.pump();
      expect(find.byTooltip('Vollbild beenden'), findsOneWidget);

      // Gone only for a moment (scan, reload after a hiccup): stays open.
      video.format.value = null;
      await tester.pump(videoCloseCheckDelay ~/ 2);
      video.format.value = const VideoFormat(width: 1280, height: 720);
      await tester.pump(videoCloseCheckDelay * 2);
      expect(find.byType(VideoFullscreenScreen), findsOneWidget);

      // The next episode has no picture: full screen closes by itself.
      video.format.value = null;
      await settle(tester);
      expect(find.byType(VideoFullscreenScreen), findsNothing);
      expect(find.byType(PlayerCover), findsOneWidget);
      expect(video.users, 0);
      // Upright for a moment, then the phone may turn freely again.
      final orientations = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            orientations.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pump(videoPortraitHold);
      expect(orientations, [<Object?>[]]);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'video episode: download asks Wi-Fi or now; "Bild" off shows the cover',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final video = FakeVideoOutput();
      addTearDown(video.dispose);
      await pumpApp(
        tester,
        overrides: [videoOutputProvider.overrideWithValue(video)],
      );
      await tester.runAsync(
        () =>
            ProviderScope.containerOf(
                  tester.element(find.byType(NavigationBar)),
                )
                .read(podcastRepositoryProvider)
                .subscribe('https://video.example.com/feed'),
      );
      await settle(tester);

      // Audio: no question, right away as before.
      await tester.longPress(find.text('Folge ohne Bild'));
      await settle(tester);
      await tester.tap(find.text('Herunterladen'));
      await settle(tester);
      expect(find.text('Video-Folge herunterladen?'), findsNothing);
      expect(downloadEngine.active.values.single.wifiOnly, isFalse);

      // Video: the question; canceled → nothing.
      await tester.longPress(find.text('Folge mit Bild'));
      await settle(tester);
      await tester.tap(find.text('Herunterladen'));
      await settle(tester);
      expect(find.text('Video-Folge herunterladen?'), findsOneWidget);
      expect(find.text('Video-Folgen sind meist sehr groß.'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(downloadEngine.active, hasLength(1));

      // "Nur WLAN" (suggested) waits for Wi-Fi.
      await tester.longPress(find.text('Folge mit Bild'));
      await settle(tester);
      await tester.tap(find.text('Herunterladen'));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Nur WLAN'));
      await settle(tester);
      expect(downloadEngine.active, hasLength(2));
      expect(
        downloadEngine.active.values.where((d) => d.wifiOnly),
        hasLength(1),
      );

      // Optionen → "Bild bei Video-Folgen" off: the player keeps the cover
      // and never asks for the picture.
      await tester.tap(find.text('Folge mit Bild'));
      await settle(tester);
      await tester.tap(find.text('Optionen'));
      await settle(tester);
      final pictureSwitch = find.widgetWithText(
        SwitchListTile,
        'Bild bei Video-Folgen',
      );
      await tester.scrollUntilVisible(pictureSwitch, 200);
      // Away from the mini player at the bottom edge.
      await tester.drag(pictureSwitch, const Offset(0, -150));
      await settle(tester);
      await tester.tap(pictureSwitch);
      await settle(tester);
      expect(
        await tester.runAsync(
          () => SettingsRepository(db).get(SettingsKeys.videoPicture),
        ),
        'false',
      );
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      video.format.value = const VideoFormat(width: 1280, height: 720);
      await settle(tester);
      expect(find.byType(PlayerCover), findsOneWidget);
      expect(find.byType(VideoPicture), findsNothing);
      expect(video.users, 0);
      // On again: the picture.
      await tester.runAsync(
        () => SettingsRepository(db).remove(SettingsKeys.videoPicture),
      );
      await settle(tester);
      expect(find.byType(VideoPicture), findsOneWidget);
      expect(video.users, 1);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'Optionen: shaking extends the sleep timer (switch)',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.tap(find.text('Optionen'));
      await settle(tester);
      final shakeSwitch = find.widgetWithText(
        SwitchListTile,
        'Schütteln verlängert den Sleep-Timer',
      );
      await tester.scrollUntilVisible(shakeSwitch, 200);
      expect(tester.widget<SwitchListTile>(shakeSwitch).value, isTrue);
      await tester.tap(shakeSwitch);
      await settle(tester);
      expect(
        await tester.runAsync(
          () => SettingsRepository(db).get(SettingsKeys.sleepShake),
        ),
        'false',
      );
      expect(tester.widget<SwitchListTile>(shakeSwitch).value, isFalse);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'video episode: picture-in-picture only while a playing video is shown',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final video = FakeVideoOutput();
      addTearDown(video.dispose);
      final pip = FakePictureInPicture();
      addTearDown(pip.dispose);
      await pumpApp(
        tester,
        overrides: [
          videoOutputProvider.overrideWithValue(video),
          pictureInPictureProvider.overrideWithValue(pip),
        ],
      );
      await tester.runAsync(
        () =>
            ProviderScope.containerOf(
                  tester.element(find.byType(NavigationBar)),
                )
                .read(podcastRepositoryProvider)
                .subscribe('https://video.example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.text('Folge mit Bild'));
      await settle(tester);
      // Playing, but no picture on screen: Home stays Home.
      expect(pip.playing, isTrue);
      expect(pip.wanted, isFalse);

      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      video.format.value = const VideoFormat(width: 1280, height: 720);
      video.picture.value = 3;
      await settle(tester);
      expect(pip.wanted, isTrue);
      expect(pip.size, (1280, 720));
      expect(pip.labels['pause'], 'Pause');

      // In the small window only the video shows; the app waits offstage.
      pip.active.value = true;
      await tester.pump();
      expect(find.byType(Texture), findsOneWidget);
      expect(find.text('Folge mit Bild'), findsNothing);
      expect(video.users, 2); // player (offstage) + window
      pip.active.value = false;
      await tester.pump();
      expect(find.text('Folge mit Bild'), findsWidgets);
      expect(video.users, 1);

      // Paused: no window when leaving.
      await tester.tap(find.byType(PlayPauseButton).last);
      await settle(tester);
      expect(pip.wanted, isFalse);
      expect(pip.playing, isFalse);
      await tester.tap(find.byType(PlayPauseButton).last);
      await settle(tester);
      expect(pip.wanted, isTrue);

      // Optionen → "Bild im Bild" off.
      await tester.runAsync(
        () => SettingsRepository(db).set(SettingsKeys.videoPip, 'false'),
      );
      await settle(tester);
      expect(pip.wanted, isFalse);

      await disposeApp(tester);
    },
  );

  /// Plays "Erste Folge" in the full player at the given view size.
  Future<void> openPlayerAt(
    WidgetTester tester,
    Size physicalSize, {
    String language = 'de',
  }) async {
    tester.view
      ..physicalSize = physicalSize
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester, language: language);
    await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://example.com/feed'),
    );
    await settle(tester);
    await tester.tap(find.text('Erste Folge'));
    await settle(tester);
    await tester.tap(find.byType(MiniPlayer));
    await settle(tester);
  }

  testWidgets(
    'player: seek bar, play row and the four buttons stay put while the '
    'rest scrolls',
    timeout: timeout,
    (tester) async {
      await openPlayerAt(tester, const Size(1080, 2340));
      Rect rect(Finder f) => tester.getRect(f.first);
      final seek = rect(find.byType(Slider));
      final play = rect(find.byType(PlayPauseButton));
      final skip = rect(find.byTooltip('30 Sekunden vor'));
      final bookmark = rect(find.byKey(PlayerActionBar.bookmarkKey));
      final speed = rect(find.byKey(PlayerActionBar.speedKey));
      final description = rect(find.byType(EpisodeDescriptionSection));
      final screen = tester.view.physicalSize.height / 3;

      // The buttons sit at the bottom edge; the description above them.
      expect(speed.bottom, greaterThan(screen - 80));
      expect(bookmark.top, greaterThan(play.bottom));
      expect(play.top, greaterThan(seek.bottom));

      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -300),
      );
      await settle(tester);
      expect(rect(find.byType(Slider)), seek);
      expect(rect(find.byType(PlayPauseButton)), play);
      expect(rect(find.byTooltip('30 Sekunden vor')), skip);
      expect(rect(find.byKey(PlayerActionBar.bookmarkKey)), bookmark);
      expect(rect(find.byKey(PlayerActionBar.speedKey)), speed);
      // ... while the description moved with the scrolling content.
      expect(
        rect(find.byType(EpisodeDescriptionSection)).top,
        lessThan(description.top),
      );

      await disposeApp(tester);
    },
  );

  testWidgets(
    'player in landscape: info on the left, controls on the right',
    timeout: timeout,
    (tester) async {
      // A phone turned sideways: 800 x 360 dp.
      await openPlayerAt(tester, const Size(2400, 1080));
      Rect rect(Finder f) => tester.getRect(f.first);
      final half = tester.view.physicalSize.width / 3 / 2;
      final cover = rect(find.byType(PlayerCover));
      final seek = rect(find.byType(Slider));
      final play = rect(find.byType(PlayPauseButton));
      final speed = rect(find.byKey(PlayerActionBar.speedKey));
      final bookmark = rect(find.byKey(PlayerActionBar.bookmarkKey));

      // Cover and title left, all controls right of the middle.
      expect(cover.right, lessThanOrEqualTo(half));
      expect(find.text('Erste Folge').evaluate(), isNotEmpty);
      expect(seek.left, greaterThanOrEqualTo(half));
      expect(play.left, greaterThanOrEqualTo(half));
      expect(bookmark.left, greaterThanOrEqualTo(half));
      // Still seek bar above the play row above the four buttons.
      expect(seek.bottom, lessThan(play.top));
      expect(play.bottom, lessThan(bookmark.top));
      // Everything on screen (no overflow below the edge).
      expect(speed.bottom, lessThanOrEqualTo(360));

      await disposeApp(tester);
    },
  );

  testWidgets(
    'player: the four buttons are labelled when wide, short in portrait, '
    'icons only when narrow',
    timeout: timeout,
    (tester) async {
      await openPlayerAt(tester, const Size(3600, 2340));
      Finder inside(Key key, Finder what) =>
          find.descendant(of: find.byKey(key), matching: what);

      // Wide (landscape): everything spelled out.
      expect(find.text('Lesezeichen setzen'), findsOneWidget);
      expect(find.text('Sleep-Timer'), findsOneWidget);
      expect(find.text('Boost: Aus'), findsOneWidget);
      expect(find.text('Tempo: Aus'), findsOneWidget);

      // Portrait: icons; boost with its dB value, tempo with its factor.
      tester.view.physicalSize = const Size(1200, 2340);
      await settle(tester);
      expect(find.text('Lesezeichen setzen'), findsNothing);
      expect(
        inside(PlayerActionBar.bookmarkKey, find.byType(Text)),
        findsNothing,
      );
      expect(inside(PlayerActionBar.sleepKey, find.byType(Text)), findsNothing);
      expect(
        inside(PlayerActionBar.boostKey, find.text('Aus')),
        findsOneWidget,
      );
      expect(
        inside(PlayerActionBar.speedKey, find.text('1,0x')),
        findsOneWidget,
      );
      expect(find.byTooltip('Lesezeichen setzen'), findsOneWidget);

      // Very narrow (or a huge font): icons only.
      tester.view.physicalSize = const Size(1050, 2340);
      await settle(tester);
      for (final key in [
        PlayerActionBar.bookmarkKey,
        PlayerActionBar.sleepKey,
        PlayerActionBar.boostKey,
        PlayerActionBar.speedKey,
      ]) {
        expect(inside(key, find.byType(Text)), findsNothing, reason: '$key');
      }
      expect(find.byTooltip('Tempo: Aus'), findsOneWidget);
      expect(find.byTooltip('Boost: Aus'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'player: a long press on the sleep timer says how long it still runs',
    timeout: timeout,
    (tester) async {
      await openPlayerAt(tester, const Size(1080, 2340));
      Future<void> longPress() async {
        await tester.longPress(find.byKey(PlayerActionBar.sleepKey));
        await settle(tester);
      }

      await longPress();
      expect(find.text('Sleep-Timer ist aus'), findsOneWidget);

      handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 25)));
      await longPress();
      expect(find.text('Sleep-Timer: noch 25 Minuten'), findsOneWidget);

      handler.setSleepTimer(const SleepTimerAtEpisodeEnd());
      await longPress();
      expect(find.text('Sleep-Timer: bis Ende der Folge'), findsOneWidget);
      // A long press does not open the choice.
      expect(find.byType(SimpleDialog), findsNothing);

      handler.setSleepTimer(const SleepTimerOff());
      await disposeApp(tester);
    },
  );

  testWidgets(
    'player: spelled-out buttons say "normal" speed, not "no" (Spanish)',
    timeout: timeout,
    (tester) async {
      await openPlayerAt(tester, const Size(3600, 2340), language: 'es');
      expect(find.text('Velocidad: normal'), findsOneWidget);
      expect(find.text('Boost: No'), findsOneWidget);
      await disposeApp(tester);
    },
  );

  testWidgets(
    'player: a picture that cannot be loaded leaves the plain surface (no veil)',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final pictures = Directory.systemTemp.createTempSync('broken_pic_');
      addTearDown(() => pictures.deleteSync(recursive: true));
      await pumpApp(
        tester,
        overrides: [
          chapterImagesDirectoryProvider.overrideWithValue(
            () async => pictures,
          ),
        ],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      final episode = await tester.runAsync(
        () => db.select(db.episodes).getSingle(),
      );
      // A "picture" that is no image at all.
      await tester.runAsync(() async {
        final reference = await container
            .read(chapterImageStoreProvider)
            .save(
              episode!.id,
              0,
              Uint8List.fromList(List.filled(64, 7)),
              'png',
            );
        await (db.update(db.chapters)..where((c) => c.startMs.equals(0))).write(
          ChaptersCompanion(imageUrl: Value(reference)),
        );
      });
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await settle(tester);
      expect(find.byType(ImageFiltered), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'player: the control panel is a card inset from the edges, with a '
    'shadow on all sides',
    timeout: timeout,
    (tester) async {
      await openPlayerAt(tester, const Size(1080, 2340));
      final card = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            ((w.decoration as BoxDecoration).boxShadow?.isNotEmpty ?? false),
      );
      expect(card, findsOneWidget);
      final decoration =
          tester.widget<DecoratedBox>(card).decoration as BoxDecoration;
      // A shadow around (no offset) and one more toward the picture above.
      expect(decoration.boxShadow!.any((s) => s.offset == Offset.zero), isTrue);
      expect(decoration.boxShadow!.any((s) => s.offset.dy < 0), isTrue);
      expect(decoration.borderRadius, isNotNull);

      // Inset: 12 from the left, right and bottom edge.
      final rect = tester.getRect(card);
      final screen = tester.view.physicalSize / 3;
      expect(rect.left, 12);
      expect(rect.right, screen.width - 12);
      expect(rect.bottom, screen.height - 12);
      // It holds seek bar, play row and the four buttons.
      expect(rect.top, lessThan(tester.getRect(find.byType(Slider)).top));

      await disposeApp(tester);
    },
  );

  testWidgets(
    'holding the skip buttons scans; a tap still skips',
    timeout: timeout,
    (tester) async {
      await openPlayerAt(tester, const Size(1080, 2340));
      final start = handler.position;

      // A tap: +30 s as before.
      await tester.tap(find.byTooltip('30 Sekunden vor'));
      await settle(tester);
      expect(handler.position - start, const Duration(seconds: 30));
      expect(handler.isScanning, isFalse);

      // Held: the position runs on, the audio is not played meanwhile.
      final before = handler.position;
      final gesture = await tester.startGesture(
        tester.getCenter(find.byTooltip('30 Sekunden vor')),
      );
      // The long press fires after 500 ms; the audio is unloaded (a
      // database write, hence the real-time settle), then the scan runs.
      await settle(tester);
      await settle(tester);
      expect(handler.isScanning, isTrue);
      expect(
        handler.position - before,
        greaterThan(const Duration(minutes: 1)),
      );
      expect(engine.state.playing, isFalse);

      // Released: scanning ends and playback goes on from there.
      await gesture.up();
      await settle(tester);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await settle(tester);
      expect(handler.isScanning, isFalse);
      expect(engine.state.playing, isTrue);

      await disposeApp(tester);
    },
  );

  for (final (name, size) in [
    ('portrait', const Size(1080, 2340)),
    ('landscape', const Size(2340, 1080)),
  ]) {
    testWidgets('speed dialog: custom speed ($name)', timeout: timeout, (
      tester,
    ) async {
      await openPlayerAt(tester, size);
      // As many as are kept, plus the one in use: must fit.
      await tester.runAsync(
        () =>
            SettingsRepository(db)
                .set(SettingsKeys.customSpeeds, '1.25,2.25,3.25,3.75,4.75'),
      );
      await tester.tap(find.byKey(PlayerActionBar.speedKey));
      await settle(tester);
      for (final label in ['Aus (1,0x)', '2,0x', '1,25x', '4,75x']) {
        expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
      }
      // Nothing above 2,0x is offered, only entered.
      expect(find.widgetWithText(ChoiceChip, '2,5x'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, '3,0x'), findsNothing);

      Future<void> open() async {
        await tester.ensureVisible(find.text('Eigenes Tempo…'));
        await tester.tap(find.text('Eigenes Tempo…'));
        await settle(tester);
      }

      // Out of range: not accepted, the dialog says so.
      await open();
      await tester.enterText(find.byType(TextField), '9');
      await settle(tester);
      expect(find.text('0,5 bis 5,0'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, 'Speichern');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      // A sixth one pushes out the first.
      await tester.enterText(find.byType(TextField), '4,3');
      await settle(tester);
      await tester.tap(save);
      await settle(tester);
      expect(handler.speed, 4.3);
      expect(engine.speed, 4.3);
      final chip = find.widgetWithText(ChoiceChip, '4,3x');
      expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
      expect(find.widgetWithText(ChoiceChip, '1,25x'), findsNothing);
      await disposeApp(tester);
    });
  }

  testWidgets(
    'speed dialog: "Nur für diesen Podcast" keeps the global speed',
    timeout: timeout,
    (tester) async {
      await openPlayerAt(tester, const Size(3600, 2340));
      Future<void> openSpeed() async {
        await tester.tap(find.byKey(PlayerActionBar.speedKey));
        await settle(tester);
      }

      // Global: 1,2x.
      await openSpeed();
      expect(find.text('Nur für diesen Podcast'), findsOneWidget);
      await tester.tap(find.text('1,2x'));
      await settle(tester);
      Navigator.of(tester.element(find.text('Abspielgeschwindigkeit'))).pop();
      await settle(tester);
      expect(find.text('Tempo: 1,2x'), findsOneWidget);

      // Switch on, then 2,0x: only this podcast.
      await openSpeed();
      await tester.tap(find.byType(Switch));
      await settle(tester);
      await tester.tap(find.text('2,0x'));
      await settle(tester);
      Navigator.of(tester.element(find.text('Abspielgeschwindigkeit'))).pop();
      await settle(tester);
      expect(find.text('Tempo: 2,0x'), findsOneWidget);
      expect(handler.speed, 2);
      final stored = await tester.runAsync(() async {
        final podcast = await db.select(db.podcasts).getSingle();
        final global = await SettingsRepository(db)
            .getDouble(SettingsKeys.playbackSpeed);
        return (podcast.speed, global);
      });
      expect(stored, (2.0, 1.2));

      // Switch off: back to the global 1,2x.
      await openSpeed();
      await tester.tap(find.byType(Switch));
      await settle(tester);
      Navigator.of(tester.element(find.text('Abspielgeschwindigkeit'))).pop();
      await settle(tester);
      expect(find.text('Tempo: 1,2x'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'tapping the remaining time shows the total length, remembered',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // The player agrees with the feed (a differing length would count as
      // the real one, docs/playback.md).
      engine.fakeDuration = const Duration(minutes: 65);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);

      Future<String?> stored() async => tester.runAsync<String?>(
        () => SettingsRepository(db).get(SettingsKeys.showTotalTime),
      );
      final remaining = find.textContaining(RegExp(r'^-\d'));
      expect(remaining, findsOneWidget);
      expect(await stored(), isNull);

      await tester.tap(remaining);
      await settle(tester);
      // The episode's length: feed and player agree (65 min).
      expect(remaining, findsNothing);
      expect(find.text('1:05:00'), findsOneWidget);
      expect(await stored(), 'true');

      await tester.tap(find.text('1:05:00'));
      await settle(tester);
      expect(remaining, findsOneWidget);
      expect(await stored(), isNull);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'speed button: choice is shown, remaining time gets the real time',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize =
            const Size(3600, 2340) // wide: labelled buttons
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // The player agrees with the feed (a differing length would count as
      // the real one, docs/playback.md).
      engine.fakeDuration = const Duration(minutes: 65);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.byType(MiniPlayer));
      await settle(tester);

      expect(find.text('-1:05:00'), findsOneWidget);
      await tester.ensureVisible(find.text('Tempo: Aus'));
      await tester.tap(find.text('Tempo: Aus'));
      await settle(tester);
      expect(find.text('Aus (1,0x)'), findsOneWidget);
      await tester.tap(find.text('1,5x'));
      await settle(tester);
      Navigator.of(tester.element(find.text('Abspielgeschwindigkeit'))).pop();
      await settle(tester);

      expect(find.text('Tempo: 1,5x'), findsOneWidget);
      expect(handler.speed, 1.5);
      // 65 min at 1.5x take 43:20.
      expect(find.text('-1:05:00 (-43:20)'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'podcast page links to the website and the support page',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      await tester.runAsync(
        () => db
            .update(db.podcasts)
            .write(
              const PodcastsCompanion(
                websiteUrl: Value('https://www.example.com/podcast'),
                fundingUrl: Value('https://steadyhq.com/de/p'),
                fundingLabel: Value('Unterstütze uns auf Steady'),
              ),
            ),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);

      await tester.tap(find.text('example.com'));
      await settle(tester);
      await tester.tap(find.text('Unterstütze uns auf Steady'));
      await settle(tester);
      expect(appPlatform.opened, [
        'https://www.example.com/podcast',
        'https://steadyhq.com/de/p',
      ]);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'seasons: chips filter, listening order, labels on the cover',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://seasons.example.com/feed'),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Staffel-Podcast'));
      await settle(tester);

      // Serial: listening order, not newest first.
      double top(String title) => tester.getTopLeft(find.text(title)).dy;
      expect(
        top('Erste Staffel Teil 1'),
        lessThan(top('Erste Staffel Teil 2')),
      );
      expect(top('Erste Staffel Teil 2'), lessThan(top('Neue Staffel Teil 1')));
      expect(find.text('S1·1'), findsOneWidget);
      expect(find.text('S2·1'), findsOneWidget);

      // The chip row scrolls sideways (wide test font).
      final season2 = find.widgetWithText(ChoiceChip, 'Staffel 2');
      await tester.ensureVisible(season2);
      await tester.tap(season2);
      await settle(tester);
      expect(find.text('Neue Staffel Teil 1'), findsOneWidget);
      expect(find.text('Erste Staffel Teil 1'), findsNothing);

      final all = find.widgetWithText(ChoiceChip, 'Alle');
      await tester.ensureVisible(all);
      await tester.tap(all);
      await settle(tester);
      expect(find.text('Erste Staffel Teil 1'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'while a playlist plays: "play next" and "add to the end" in the menu',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      final playlists = container.read(playlistRepositoryProvider);
      final podcastId = await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      final first = (await tester.runAsync(
        () => db.select(db.episodes).getSingle(),
      ))!.id;
      Future<int> add(String guid, int day) async => (await tester.runAsync(
        () => db
            .into(db.episodes)
            .insert(
              EpisodesCompanion.insert(
                podcastId: podcastId!,
                guid: guid,
                title: 'Folge $guid',
                audioUrl: 'https://example.com/$guid.mp3',
                pubDate: Value(DateTime.utc(2025, 6, day)),
                addedAt: DateTime.now(),
              ),
            ),
      ))!;
      final later = await add('später', 11);
      final extra = await add('extra', 12);
      final list = (await tester.runAsync(
        () => db.select(db.playlists).getSingle(),
      ))!.id;
      await tester.runAsync(() => playlists.addAll(list, [first, later]));
      final ids = (first: first, later: later, extra: extra, list: list);
      // Start the first episode from the playlist, like a user.
      await tester.tap(find.widgetWithText(NavigationDestination, 'Playlists'));
      await settle(tester);
      await tester.tap(find.text('Wiedergabeliste'));
      await settle(tester);
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      expect(handler.activePlaylistId, ids.list);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      // The mini player shows the podcast name too.
      await tester.tap(find.text('Widget-Podcast').first);
      await settle(tester);

      // Not in the playlist yet: both entries, "end" enabled.
      await tester.longPress(find.text('Folge extra'));
      await settle(tester);
      expect(find.text('Als Nächstes spielen'), findsOneWidget);
      await tester.tap(find.text('Als Nächstes spielen'));
      await settle(tester);
      Future<List<int>> order() async => [
        for (final e in (await tester.runAsync(
          () => playlists.entries(ids.list),
        ))!)
          e.item.episodeId,
      ];
      expect(await order(), [ids.first, ids.extra, ids.later]);

      // Now in it: "add to the end" is disabled.
      await tester.longPress(find.text('Folge extra'));
      await settle(tester);
      final append = tester.widget<ListTile>(
        find.widgetWithText(
          ListTile,
          'Ans Ende der Playlist „Wiedergabeliste“ anfügen',
        ),
      );
      expect(append.enabled, isFalse);
      Navigator.of(tester.element(find.text('Als Nächstes spielen'))).pop();
      await settle(tester);

      // The currently playing episode gets no queue entries.
      await tester.longPress(find.text('Erste Folge').first);
      await settle(tester);
      expect(find.text('Als Nächstes spielen'), findsNothing);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'Optionen → Abspielverlauf lists played episodes, tap plays again',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      await tester.ensureVisible(find.text('Abspielverlauf'));
      await tester.tap(find.text('Abspielverlauf'));
      await settle(tester);
      expect(find.text('Noch keine Folge zu Ende gehört'), findsOneWidget);

      final episode = await tester.runAsync(
        () => db.select(db.episodes).getSingle(),
      );
      await tester.runAsync(
        () =>
            container.read(historyRepositoryProvider).addFinished(episode!.id),
      );
      await settle(tester);
      expect(find.text('Erste Folge'), findsOneWidget);
      // Podcast name on its own single line, the date below it.
      final name = tester.widget<Text>(find.text('Widget-Podcast'));
      expect(name.maxLines, 1);

      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      expect(handler.currentEpisodeId, episode!.id);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'the progress bar keeps its width with or without a status symbol',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      // In progress (bar visible), no symbol on the right.
      await tester.runAsync(
        () => db
            .update(db.episodes)
            .write(
              const EpisodesCompanion(
                status: Value(EpisodeStatus.inProgress),
                positionMs: Value(600000),
              ),
            ),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);
      final bar = find.byType(LinearProgressIndicator);
      final without = tester.getSize(bar).width;

      // Now playing: the "now playing" symbol appears on the right.
      await tester.tap(find.text('Erste Folge'));
      await settle(tester);
      expect(find.byIcon(Icons.graphic_eq), findsOneWidget);
      expect(tester.getSize(bar.first).width, without);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'podcast page menu: play all unplayed episodes',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.byType(PopupMenuButton<void>));
      await settle(tester);
      expect(find.text('Alle neuen Episoden abspielen'), findsOneWidget);
      expect(
        find.text('Ungespielte Episoden seit … abspielen'),
        findsOneWidget,
      );
      await tester.tap(find.text('Alle ungespielten Episoden abspielen'));
      await settle(tester);

      // Only one playlist: no chooser, it plays right away.
      final episode = await tester.runAsync(
        () => db.select(db.episodes).getSingle(),
      );
      expect(handler.currentEpisodeId, episode!.id);
      expect(handler.playbackState.value.playing, isTrue);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'long press on a subscription: unplayed episodes into a playlist',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      final second = await tester.runAsync(
        () => container.read(playlistRepositoryProvider).create('Unterwegs'),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);

      await tester.longPress(find.text('Widget-Podcast'));
      await settle(tester);
      expect(find.text('Alle neuen Episoden in Playlist'), findsOneWidget);
      // Only the initial import so far: nothing is "new".
      expect(
        find.text('Keine neuen Folgen in den letzten 96 Stunden'),
        findsOneWidget,
      );

      await tester.tap(find.text('Alle ungespielten Episoden in Playlist'));
      await settle(tester);
      // Two playlists: the user chooses.
      await tester.tap(find.text('Unterwegs'));
      await settle(tester);

      final entries = await tester.runAsync(
        () => container.read(playlistRepositoryProvider).entries(second!),
      );
      final episodes = await tester.runAsync(
        () => db.select(db.episodes).get(),
      );
      expect(entries, hasLength(episodes!.length));
      expect(entries!.first.item.playlistId, second);
      // Only added: nothing starts playing (user wish 2026-10-03).
      expect(handler.currentEpisodeId, isNull);
      expect(handler.playbackState.value.playing, isFalse);
      expect(find.textContaining('zu „Unterwegs“ hinzugefügt'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'long press → unplayed episodes since a chosen date',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      final podcastId = await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      // Two more episodes: the day before this month began, and today.
      final today = DateTime.now();
      final monthStart = DateTime(today.year, today.month);
      await tester.runAsync(
        () => db.batch(
          (b) => b.insertAll(db.episodes, [
            for (final (guid, date) in [
              ('alt', monthStart.subtract(const Duration(days: 1))),
              ('neu', DateTime(today.year, today.month, today.day)),
            ])
              EpisodesCompanion.insert(
                podcastId: podcastId!,
                guid: guid,
                title: 'Folge $guid',
                audioUrl: 'https://example.com/$guid.mp3',
                pubDate: Value(date),
                addedAt: today,
              ),
          ]),
        ),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);

      await tester.longPress(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.text('Ungespielte Episoden seit … in Playlist'));
      await settle(tester);

      // The calendar opens on this month: pick its first day.
      await tester.tap(find.text('1').last);
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);

      // Only one playlist exists: no chooser, straight into it.
      final playlist = await tester.runAsync(
        () => db.select(db.playlists).getSingle(),
      );
      final entries = await tester.runAsync(
        () => container.read(playlistRepositoryProvider).entries(playlist!.id),
      );
      expect(entries!.map((e) => e.episode.guid), ['neu']);
      expect(handler.playbackState.value.playing, isFalse);
      expect(find.textContaining('1 Folge zu'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'typing a date offers a keyboard with "." (Samsung)',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 2; // the text-input dialog needs some height
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.longPress(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.text('Ungespielte Episoden seit … in Playlist'));
      await settle(tester);
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await settle(tester);

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.keyboardType, TextInputType.text);

      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      await disposeApp(tester);
    },
  );

  testWidgets('the "Neu" dot marks only fresh episodes', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    final podcastId = await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://example.com/feed'),
    );
    await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
    await settle(tester);
    await tester.tap(find.text('Widget-Podcast'));
    await settle(tester);
    // Only the initial import: unplayed, but not fresh → no dot.
    expect(find.text('Erste Folge'), findsOneWidget);
    expect(find.byTooltip('Neu'), findsNothing);

    // A later refresh brings a new episode → dot.
    final podcast = await tester.runAsync(
      () => db.select(db.podcasts).getSingle(),
    );
    await tester.runAsync(
      () => db
          .into(db.episodes)
          .insert(
            EpisodesCompanion.insert(
              podcastId: podcastId!,
              guid: 'frisch',
              title: 'Frische Folge',
              audioUrl: 'https://example.com/frisch.mp3',
              pubDate: Value(DateTime.now()),
              addedAt: podcast!.subscribedAt.add(const Duration(minutes: 1)),
            ),
          ),
    );
    await settle(tester);
    expect(find.text('Frische Folge'), findsOneWidget);
    expect(find.byTooltip('Neu'), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('the progress bar appears only from 15 s on', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.runAsync(
      () =>
          ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
              .read(podcastRepositoryProvider)
              .subscribe('https://example.com/feed'),
    );
    await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
    await settle(tester);
    await tester.tap(find.text('Widget-Podcast'));
    await settle(tester);
    Future<void> setEpisode(int positionMs) async {
      await tester.runAsync(
        () => db
            .update(db.episodes)
            .write(
              EpisodesCompanion(
                status: const Value(EpisodeStatus.inProgress),
                positionMs: Value(positionMs),
                durationMs: const Value(600000),
              ),
            ),
      );
      await settle(tester);
    }

    // "In progress" but rewound to the start: no empty bar.
    await setEpisode(0);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await setEpisode(14999);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await setEpisode(15000);
    expect(find.byType(LinearProgressIndicator), findsWidgets);

    await disposeApp(tester);
  });

  testWidgets(
    'a finished episode shows as played, not as playing',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.text('Erste Folge').first);
      await settle(tester);
      expect(find.byTooltip('Läuft gerade'), findsOneWidget);

      // Streamed to the end, nothing follows.
      await tester.runAsync(() async {
        engine.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await settle(tester);

      expect(
        handler.currentEpisodeId,
        isNotNull,
        reason: 'still in the mini player',
      );
      expect(find.byTooltip('Läuft gerade'), findsNothing);
      expect(find.byTooltip('Gespielt'), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'marks played episodes as unplayed since a date',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final podcastId = await tester.runAsync(
        () => ProviderScope.containerOf(
          tester.element(find.byType(NavigationBar)),
        ).read(podcastRepositoryProvider).subscribe('https://example.com/feed'),
      );
      final today = DateTime.now();
      await tester.runAsync(
        () => db
            .into(db.episodes)
            .insert(
              EpisodesCompanion.insert(
                podcastId: podcastId!,
                guid: 'heute',
                title: 'Heutige Folge',
                audioUrl: 'https://example.com/heute.mp3',
                pubDate: Value(DateTime(today.year, today.month, today.day, 6)),
                status: const Value(EpisodeStatus.played),
                playedAt: Value(today),
                addedAt: today,
              ),
            ),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Abos'));
      await settle(tester);
      await tester.tap(find.text('Widget-Podcast'));
      await settle(tester);
      await tester.tap(find.byType(PopupMenuButton<void>));
      await settle(tester);
      // Right below "Als gespielt markieren bis …".
      expect(find.text('Als gespielt markieren bis …'), findsOneWidget);
      await tester.tap(find.text('Als ungespielt markieren seit …'));
      await settle(tester);

      // Calendar opens on today: confirm.
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(
        find.textContaining('1 gespielte Folge seit einschließlich'),
        findsOneWidget,
      );
      await tester.tap(find.text('Markieren'));
      await settle(tester);

      expect(find.text('1 Folge als ungespielt markiert'), findsOneWidget);
      final episode = await tester.runAsync(
        () => (db.select(
          db.episodes,
        )..where((e) => e.guid.equals('heute'))).getSingle(),
      );
      expect(episode!.status, EpisodeStatus.newEpisode);

      await disposeApp(tester);
    },
  );

  testWidgets('playlist menu: sort and download everything', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(NavigationBar)),
    );
    final podcastId = await tester.runAsync(
      () => container
          .read(podcastRepositoryProvider)
          .subscribe('https://example.com/feed'),
    );
    final playlistId = (await tester.runAsync(
      () => db.select(db.playlists).getSingle(),
    ))!.id;
    // One write only: a second statement inside runAsync would wait for the
    // database lock held by the app's live queries in the paused fake time.
    await tester.runAsync(
      () => db.batch((b) {
        for (final (i, (guid, year)) in [
          ('Alt', 2020),
          ('Neu', 2026),
        ].indexed) {
          b
            ..insert(
              db.episodes,
              EpisodesCompanion.insert(
                id: Value(1000 + i),
                podcastId: podcastId!,
                guid: guid,
                title: 'Folge $guid',
                audioUrl: 'https://example.com/$guid.mp3',
                pubDate: Value(DateTime.utc(year)),
                addedAt: DateTime.now(),
              ),
            )
            ..insert(
              db.playlistItems,
              PlaylistItemsCompanion.insert(
                playlistId: playlistId,
                episodeId: 1000 + i,
                position: i,
                addedAt: DateTime.now(),
              ),
            );
        }
      }),
    );
    Future<List<String>> order() async => [
      for (final e in (await tester.runAsync(
        () => container.read(playlistRepositoryProvider).entries(playlistId),
      ))!)
        e.episode.title,
    ];

    await tester.tap(find.widgetWithText(NavigationDestination, 'Playlists'));
    await settle(tester);
    await tester.tap(find.text('Wiedergabeliste'));
    await settle(tester);
    await tester.tap(find.byType(PopupMenuButton<void>).last);
    await settle(tester);
    for (final entry in [
      'Aufsteigend nach Datum sortieren',
      'Absteigend nach Datum sortieren',
      'Aufsteigend nach Namen sortieren',
      'Alles downloaden',
      'Umbenennen',
      'Playlist löschen',
    ]) {
      expect(find.text(entry), findsOneWidget, reason: entry);
    }
    await tester.tap(find.text('Absteigend nach Datum sortieren'));
    await settle(tester);
    expect(await order(), ['Folge Neu', 'Folge Alt']);
    expect(find.textContaining('neueste zuerst'), findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<void>).last);
    await settle(tester);
    await tester.tap(find.text('Alles downloaden'));
    await settle(tester);
    expect(
      find.textContaining('2 Folgen aus „Wiedergabeliste“'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Herunterladen'));
    await settle(tester);
    expect(downloadEngine.active, hasLength(2));
    expect(find.text('2 Downloads gestartet.'), findsOneWidget);

    // Overview menu: no sort options, "Fortsetzen" instead.
    container.read(routerProvider).go(Routes.playlists);
    await settle(tester);
    await tester.runAsync(
      () => container
          .read(playlistRepositoryProvider)
          .setLastEpisode(playlistId, 1000),
    );
    await tester.tap(find.byType(PopupMenuButton<void>));
    await settle(tester);
    expect(find.text('Aufsteigend nach Datum sortieren'), findsNothing);
    expect(find.text('Alles downloaden'), findsOneWidget);
    await tester.tap(find.text('Fortsetzen'));
    await settle(tester);
    // 1000 ("Folge Alt") is second after the sort, but it was played last.
    expect(handler.currentEpisodeId, 1000);
    expect(handler.activePlaylistId, playlistId);

    await disposeApp(tester);
  });

  testWidgets('a playlist gets a category color', timeout: timeout, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Playlists'));
    await settle(tester);
    // The tile's gradient (null = no color).
    Gradient? tileGradient() =>
        (tester
                    .widget<Ink>(
                      find.ancestor(
                        of: find.widgetWithText(ListTile, 'Wiedergabeliste'),
                        matching: find.byType(Ink),
                      ),
                    )
                    .decoration!
                as BoxDecoration)
            .gradient;
    expect(tileGradient(), isNull);

    await tester.tap(find.byType(PopupMenuButton<void>));
    await settle(tester);
    await tester.tap(find.text('Farbe…'));
    await settle(tester);
    for (final name in [
      'Rot',
      'Orange',
      'Gelb',
      'Grün',
      'Blau',
      'Indigo',
      'Violett',
      'Keine Farbe',
    ]) {
      expect(find.byTooltip(name), findsOneWidget, reason: name);
    }
    await tester.tap(find.byTooltip('Grün'));
    await settle(tester);
    final playlist = await tester.runAsync(
      () => db.select(db.playlists).getSingle(),
    );
    expect(playlist!.color, PlaylistColor.green);
    // Green, fading to transparent.
    final colors = (tileGradient()! as LinearGradient).colors;
    expect(colors.first.a, greaterThan(0));
    expect(colors.last.a, 0);
    expect(colors.first.g, greaterThan(colors.first.r));

    // The playlist's own screen: tinted app bar, gradient below.
    await tester.tap(find.text('Wiedergabeliste'));
    await settle(tester);
    expect(
      tester.widget<AppBar>(find.byType(AppBar).last).backgroundColor,
      isNotNull,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Ink &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).gradient is LinearGradient,
      ),
      findsOneWidget,
    );

    // "Keine Farbe" removes it again.
    ProviderScope.containerOf(tester.element(find.byType(NavigationBar)))
        .read(routerProvider)
        .go(Routes.playlists);
    await settle(tester);
    await tester.tap(find.byType(PopupMenuButton<void>));
    await settle(tester);
    await tester.tap(find.text('Farbe…'));
    await settle(tester);
    await tester.tap(find.byTooltip('Keine Farbe'));
    await settle(tester);
    expect(tileGradient(), isNull);

    await disposeApp(tester);
  });

  testWidgets(
    'a download can be added to a chosen playlist',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NavigationBar)),
      );
      await tester.runAsync(
        () => container
            .read(podcastRepositoryProvider)
            .subscribe('https://example.com/feed'),
      );
      final second = await tester.runAsync(
        () => container.read(playlistRepositoryProvider).create('Unterwegs'),
      );
      await tester.runAsync(
        () => container
            .read(playlistRepositoryProvider)
            .setColor(second!, PlaylistColor.blue),
      );
      await settle(tester);

      await tester.longPress(find.text('Erste Folge'));
      await settle(tester);
      await tester.tap(find.text('Herunterladen'));
      await settle(tester);
      final episodeId = downloadEngine.active.keys.single;
      await tester.runAsync(
        () => downloadEngine.finish(episodeId, bytes: 2048),
      );
      await settle(tester);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Downloads'));
      await settle(tester);
      await tester.tap(find.byTooltip('Zu Playlist hinzufügen…'));
      await settle(tester);
      // Two playlists: the known chooser, colored playlists tinted there too.
      Gradient? gradientOf(String name) =>
          (tester
                      .widget<Ink>(
                        find.ancestor(
                          of: find.widgetWithText(ListTile, name),
                          matching: find.byType(Ink),
                        ),
                      )
                      .decoration!
                  as BoxDecoration)
              .gradient;
      expect(gradientOf('Unterwegs'), isA<LinearGradient>());
      expect(gradientOf('Wiedergabeliste'), isNull);
      await tester.tap(find.text('Unterwegs'));
      await settle(tester);

      expect(find.text('Zu „Unterwegs“ hinzugefügt'), findsOneWidget);
      final entries = await tester.runAsync(
        () => container.read(playlistRepositoryProvider).entries(second!),
      );
      expect(entries!.map((e) => e.episode.id), [episodeId]);

      // Opening the chooser again: ✅ marks the playlist that has it.
      await tester.tap(find.byTooltip('Zu Playlist hinzufügen…'));
      await settle(tester);
      expect(find.text('Unterwegs ✅', findRichText: true), findsOneWidget);
      expect(find.text('Wiedergabeliste', findRichText: true), findsOneWidget);
      expect(find.text('Wiedergabeliste ✅', findRichText: true), findsNothing);

      // Choosing it again asks to remove it; "Abbrechen" keeps it.
      Future<List<int>> inSecond() async => [
        for (final e in (await tester.runAsync(
          () => container.read(playlistRepositoryProvider).entries(second!),
        ))!)
          e.episode.id,
      ];
      await tester.tap(find.text('Unterwegs ✅', findRichText: true));
      await settle(tester);
      expect(find.text('Aus Playlist entfernen?'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await settle(tester);
      expect(await inSecond(), [episodeId]);

      await tester.tap(find.byTooltip('Zu Playlist hinzufügen…'));
      await settle(tester);
      await tester.tap(find.text('Unterwegs ✅', findRichText: true));
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Entfernen'));
      await settle(tester);
      expect(find.text('Aus „Unterwegs“ entfernt'), findsOneWidget);
      expect(await inSecond(), isEmpty);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'Optionen → Info: version, developer and links',
    timeout: timeout,
    (tester) async {
      tester.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await pumpApp(tester);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Optionen'));
      await settle(tester);
      await tester.scrollUntilVisible(find.text('Über die App'), 300);
      await settle(tester);
      await tester.tap(find.text('Über die App'));
      await settle(tester);

      // Version comes from Android (here: the fake), not from a constant.
      expect(find.text('Version 1.2.0 (Build 3)'), findsOneWidget);
      expect(find.text('Entwickelt von Artem A.'), findsOneWidget);
      // No payment link in the app – support is offered on GitHub.
      expect(find.textContaining('PayPal'), findsNothing);
      expect(find.textContaining('Trinkgeld'), findsNothing);

      await tester.tap(find.text('Quellcode auf GitHub'));
      await settle(tester);
      await tester.tap(find.text('Datenschutzerklärung'));
      await settle(tester);
      expect(appPlatform.opened, [sourceCodeUrl, privacyPolicyUrl]);

      await disposeApp(tester);
    },
  );
}

Future<void> handlerSeek(
  WidgetTester tester,
  PodcastAudioHandler handler,
  Duration position,
) async {
  await tester.runAsync(() => handler.seek(position));
  await settle(tester);
}

/// Taps the part [text] of the shown notes (a link or a time): spans have no
/// widget of their own, so their recognizer is called directly.
void tapNotesSpan(WidgetTester tester, String text) {
  TextSpan? found;
  for (final rich in tester.widgetList<RichText>(
    find.descendant(
      of: find.byType(NotesText),
      matching: find.byType(RichText),
    ),
  )) {
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == text) found = span;
      return found == null;
    });
  }
  expect(found, isNotNull, reason: text);
  (found!.recognizer! as TapGestureRecognizer).onTap!();
}
