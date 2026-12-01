# EggBuddy

![EggBuddy](docs/screenshots/banner.png)

A friendly companion app for an egg-shaped robot that moves and keeps older adults company.
Free testing version: no paid services, no backend.

**Try the web preview:** see the link in this repo's *About* box (GitHub Pages).
The web preview shows the look and the games; the robot, camera and vision features need the Android app.

## What it does

| | |
|---|---|
| **Robot** | Finds the ESP32 robot over Bluetooth, hold-to-move buttons, head-pat (touch) events, live ESP32-CAM video |
| **Vision** | On-device Google ML Kit: counts sit-to-stand and arm-raise reps with form tips, estimates mood, arm signals drive the robot, fall watch |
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
