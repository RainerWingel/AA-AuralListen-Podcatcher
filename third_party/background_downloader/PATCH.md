# background_downloader 9.5.9 (BSD-3-Clause) – patched copy

Copy of https://pub.dev/packages/background_downloader 9.5.9 (sha256
`ae55e127f87397b372578fc9474568b879fa78326103c342e00160558d08e527`), without
`doc/`, `example/`, `test/` and `test_server/`. Used as a path dependency in
`pubspec.yaml`.

## Patch (helper isolates end with the app)

- New: `lib/src/isolate_owner.dart` (`endWithOwner`).
- `lib/src/persistent_storage.dart` and `lib/src/json_processor.dart`: the
  helper isolate gets the control port of the isolate that starts it
  (`Isolate.spawn` message) and calls `endWithOwner` first.

Why: the package starts two helper isolates and never ends them when the
Flutter engine is destroyed while the process stays (background search, app
swiped away). All isolates of an engine share one heap, so about 50 MB stayed
each time: 340 → 800 MB after ten background searches (docs/eviction.md,
2026-12-26). 9.8.1 still has the problem.

Update to a new upstream version: take the new release, check every
`Isolate.spawn` in `lib/`, repeat the change above, adjust the version in this
file.
