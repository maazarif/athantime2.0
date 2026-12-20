# AthanTime 2.0 — Flutter

The AthanTime "Horizon" design as a native iPhone and Android app. Same maths as the web app, plus **real scheduled notifications**: a week of alerts is queued with the system, so they arrive even when the app is closed.

## Run it
```sh
cd flutter
flutter pub get
flutter run
```
The first CI run generates and commits the `android/` and `ios/` folders. If you're working before that, run:
```sh
flutter create --org com.maazarif --project-name athantime --platforms android,ios .
python3 tool/patch_platforms.py
```

## What's where
- `lib/astro.dart`: prayer times (PrayTimes algorithm), plus sun and moon positions and moon phase
- `lib/sky.dart`: the sky theme, the gradient with stars, and the painter for the sun path, sun and moon
- `lib/main.dart`: the home screen (header, sky, next-prayer headline, prayer list)
- `lib/sheets.dart`: Settings and the per-prayer alert sheets
- `lib/notifications.dart`: schedules alerts up to 60 ahead (the iOS limit is 64)
- `lib/prefs.dart`: settings saved on the device

## CI
`.github/workflows/flutter.yml` analyzes, runs the tests, builds a release APK (downloadable from the run page), and checks that the iOS app compiles.

To install on an iPhone you need Xcode and an Apple ID: open `ios/Runner.xcworkspace`, choose your team under Signing, and run on your phone.

## Web preview
Each push to `flutter/` also builds the app for the web and publishes it to **https://maazarif.github.io/athantime2.0/app/**. The preview can't send notifications. Everything else works, with city search going through OpenStreetMap.
