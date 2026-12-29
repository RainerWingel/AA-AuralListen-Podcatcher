import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards Android settings that only show up on a real device.
void main() {
  test('cleartext http is allowed (podcast feeds link http:// audio)', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      manifest,
      contains('android:networkSecurityConfig="@xml/network_security_config"'),
    );
    final config = File(
      'android/app/src/main/res/xml/network_security_config.xml',
    ).readAsStringSync();
    expect(config, contains('<base-config cleartextTrafficPermitted="true">'));
  });

  test('no REQUEST_IGNORE_BATTERY_OPTIMIZATIONS (Google Play policy)', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, isNot(contains('REQUEST_IGNORE_BATTERY_OPTIMIZATIONS')));
  });

  test('app name: full in the system, short under the launcher icon', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:label="AA-AuralListen Podcatcher"'));
    expect(manifest, contains('android:label="AuralListen"'));
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(
      gradle,
      contains('applicationId = "io.github.rainerwingel.aurallisten"'),
    );
  });

  test('video episodes may go picture-in-picture', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:supportsPictureInPicture="true"'));
  });

  test('release builds keep the notification icons', () {
    final keep = File('android/app/src/main/res/raw/keep.xml')
        .readAsStringSync();
    expect(keep, contains('@drawable/audio_service_*'));
    expect(keep, contains('@drawable/ic_stat_podcast'));
  });

  group('backup and moving to a new phone (docs/backup.md)', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml')
        .readAsStringSync();
    String section(String name) =>
        rules.substring(rules.indexOf('<$name>'), rules.indexOf('</$name>'));

    test('no Google cloud backup, every domain excluded', () {
      expect(manifest, contains('android:allowBackup="false"'));
      expect(
        manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
      final cloud = section('cloud-backup');
      for (final domain in [
        'root',
        'file',
        'database',
        'sharedpref',
        'external',
      ]) {
        expect(cloud, contains('<exclude domain="$domain" path="." />'));
      }
      expect(cloud, isNot(contains('<include')));
    });

    test('device transfer keeps database and downloads, drops the rest', () {
      final transfer = section('device-transfer');
      expect(transfer, isNot(contains('<include')));
      // Neither the database nor the downloaded episodes are excluded.
      expect(transfer, isNot(contains('aapodcastguru')));
      expect(transfer, isNot(contains('episodes')));
      for (final path in [
        'chapter_images/',
        'coverCache.db',
        'logs/',
        'io.github.rainerwingel.aurallisten_preferences.xml',
      ]) {
        expect(transfer, contains('path="$path"'));
      }
    });
  });

  test('the background search is a job only Android can start, and it does '
      'not use WorkManager (its own timer runs without network)', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      manifest,
      matches(
        RegExp(
          r'android:name="\.BackgroundSearchService"\s+'
          r'android:permission="android\.permission\.BIND_JOB_SERVICE"',
        ),
      ),
    );
    expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
    expect(manifest, contains('android.permission.POST_NOTIFICATIONS'));
    expect(
      File(
        'android/app/src/main/kotlin/io/github/rainerwingel/aurallisten/'
        'BackgroundSearch.kt',
      ).readAsStringSync(),
      isNot(contains('import androidx.work')),
    );
  });
}
