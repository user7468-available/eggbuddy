# EggBuddy

![EggBuddy](docs/screenshots/banner.png)

A friendly companion app for an egg-shaped robot that moves and keeps older adults company.
Free testing version: no paid services, no backend.

**Try the web preview:** see the link in this repo's *About* box (GitHub Pages).
The web preview shows the look and the games; the robot, camera and vision features need the Android app.

## Install on Android

Download the APK on the phone and open it:

- **Most phones:** [EggBuddy-android.apk](https://github.com/user7468-available/eggbuddy/releases/latest/download/EggBuddy-android.apk)
- **Old 32-bit phones** (if the first one says "App not installed"): [EggBuddy-android-old-phones.apk](https://github.com/user7468-available/eggbuddy/releases/latest/download/EggBuddy-android-old-phones.apk)

These links always point at the newest version. Installing over an older EggBuddy keeps all data.
From 1.2.0 on, the app checks for updates by itself and offers to install them
(also: Settings → *Check for updates*). All versions: [Releases](https://github.com/user7468-available/eggbuddy/releases).

iPhone: see [IPHONE_INSTALL.md](IPHONE_INSTALL.md).

## Releasing a new version

1. Bump `version:` in `pubspec.yaml` (e.g. `1.3.0+4`) and write what's new in `RELEASE_NOTES.md` (short and plain: the app shows it to users).
2. Commit and push to `main`, then either `git tag v1.3.0 && git push origin v1.3.0`, or on GitHub: **Actions → Release Android app → Run workflow** (on `main`), which makes the tag itself.
3. GitHub Actions builds signed APKs and publishes the release; phones are offered the update.

The APKs must always be signed with the same key (repo secret `ANDROID_KEYSTORE_BASE64`, backup kept off-repo), or phones refuse the update.

## What it does

| | |
|---|---|
| **Robot** | Finds the ESP32 robot over Bluetooth, hold-to-move buttons, head-pat (touch) events, live ESP32-CAM video with the MediaPipe skeleton; "Face me" turns on by itself when the robot camera is on and the robot is connected (setting) |
| **Vision** | On-device Google MediaPipe (whole-body skeleton): counts sit-to-stand and arm-raise reps with form tips, estimates mood, arm signals drive the robot, "Face me" (the robot turns to keep the person in the middle of its camera), fall watch |
| **My day** | Every detection is saved locally and shown as a timeline, a day/week chart and a mood chart |
| **Play** | Daily questions, memory games and guided chair exercises, picked by time of day and history (Gemini free tier, with a built-in offline bank) |

Large text and buttons, light and dark mode, everything read aloud on request.

## Screenshots

| Home | Play | Memory game | My day | Dark mode |
|---|---|---|---|---|
| ![](docs/screenshots/home.jpg) | ![](docs/screenshots/play.jpg) | ![](docs/screenshots/memory.jpg) | ![](docs/screenshots/myday.jpg) | ![](docs/screenshots/dark.jpg) |

## Project layout

```
lib/
  core/          theme, mascot, permissions, text-to-speech
  data/          models, repositories (SQLite on Android, browser storage on web)
  features/      auth, robot, vision, log, activities, home
firmware/
  esp32_robot/   ESP32 DevKit V1: BLE, 360° servo, TTP223 touch
  esp32_cam/     ESP32-CAM: MJPEG stream over Wi-Fi
```

## Run it

```bash
flutter pub get
flutter run                  # Android phone or emulator
flutter test
```

Optional AI activities: copy `env/.env.example` to `env/.env` and add a free Gemini key
(testing only — never commit it; the web build never uses it).

## Docs

- [TESTING.md](TESTING.md) – step-by-step test with the phone, ESP32 and ESP32-CAM
- [DECISIONS.md](DECISIONS.md) – why things are built the way they are
- [SETUP_ISSUES.md](SETUP_ISSUES.md) – dev machine setup notes
