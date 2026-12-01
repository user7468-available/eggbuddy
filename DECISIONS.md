# Decisions

Choices made while building EggBuddy without waiting for sign-off. Each one is
easy to change later; the "where" column points at the code.

## General

| Decision | Why | Where |
|---|---|---|
| App name **EggBuddy**, package `com.eggbuddy.egg_buddy` | Friendly name for an egg-shaped robot | `pubspec.yaml`, `android/app/build.gradle.kts` |
| Android only, `minSdk` 24 (Android 7.0) | ML Kit, camera and BLE all work from 24; covers almost all phones in use | `android/app/build.gradle.kts` |
| Flutter 3.50 `material_ui` package for Material 3 | That is what `flutter create` generates on this Flutter version | all UI files |
| Riverpod 3 (`Notifier`, `AsyncNotifier`), no code generation | Required by the brief; no build_runner step keeps the project simple | `lib/**` |
| English UI text | The brief is in English; strings are plain literals so they're easy to translate later | UI files |

## Style (updated after "make it less dull" feedback)

| Decision | Why |
|---|---|
| Warm "egg" theme: seed colour yolk `#FFB300`, cream background, `DynamicSchemeVariant.fidelity` + `contrastLevel 0.3` | Friendly and warm but keeps strong text contrast for older eyes |
| Each section has its own accent colour (Robot = blue, Vision = lavender, My day = teal, Play = coral) | Users can recognise pages by colour as well as icon + label |
| Animated **egg mascot** drawn with `CustomPainter` (bobbing, blinking, moods: happy / neutral / sleepy / surprised / sad / offline) | Gives the app a character without image assets; mood reflects robot connection and detected mood |
| Gradient page headers, gradient feature tiles with round icon bubbles, soft egg-shaped background blobs | Decoration requested by the user; all flat colours underneath so dark mode still works |
| Big type (body 18–20 sp, titles 24–30 sp), 64 dp buttons, 84 dp nav bar, 30 dp icons | Elderly users |
| Light / Dark / Auto theme switch in the settings sheet (tap the round avatar) | Brief asks for light/dark mode |

## Phase 1 – Login

| Decision | Why |
|---|---|
| Passwords hashed with **PBKDF2-HMAC-SHA256**, 60 000 iterations, random 16-byte salt, constant-time compare, run in a background isolate | Standard slow hash using only the `crypto` package (no native deps). Verified against the RFC 7914 test vector in `test/password_hasher_test.dart` |
| Usernames are case-insensitive (stored lowercase), 3–20 chars `[a-zA-Z0-9_]`; password min 6 chars | Easy for elderly users while still requiring something |
| Session = signed-in user id in `shared_preferences` | Local-only testing version; no tokens needed |
| Same error text for unknown user and wrong password, and a dummy hash on unknown user | Doesn't reveal which usernames exist |
| **Swappable data layer**: abstract repositories in `lib/data/repositories/`, SQLite implementations in `lib/data/sqlite/`, wiring only in `lib/data/providers.dart` | To move to Firebase, write `Firebase*Repository` classes and change the providers. User ids are `String` so Firebase uids fit |

## Secrets

| Decision | Why |
|---|---|
| Gemini key lives in `env/.env` (git-ignored), loaded with `flutter_dotenv` as an optional asset; `env/.env.example` is committed | Brief asks for a git-ignored `.env`. The folder asset means a fresh clone still builds even without the file |
| ⚠️ The key is bundled inside the APK | Acceptable only for this free testing version. Before release, move Gemini calls behind a backend/Firebase function |

## Phase 2 – Robot control

| Decision | Why |
|---|---|
| BLE UUIDs = Nordic UART Service (`6e400001/2/3-b5a3-f393-e0a9-e50e24dcca9e`) | Well-known; you can test the robot with *nRF Connect* or *Serial Bluetooth Terminal* without the app |
| Text commands `F:50`, `B:50`, `L:50`, `R:50`, `S`, `W` (wiggle), `P` (ping); events `T:1`/`T:0`, `HELLO:…`, `OK:…`, `PONG`, `ERR:…` | Human-readable, easy to debug in a serial log. Full spec in `lib/features/robot/ble_protocol.dart` and the sketch header |
| **Hold-to-move D-pad** (big round buttons + big STOP) instead of a joystick | Easier and safer for elderly hands; letting go stops the robot |
| App repeats the move command every 250 ms; firmware stops if nothing arrives for 1 s | Dead-man safety: if the phone drops, locks or crashes, the robot stops |
| One 360° servo: F/B = spin CW/CCW, L/R = slower CCW/CW. `USE_TWO_SERVOS 1` in the sketch turns it into a differential drive (2nd servo on GPIO 14) | The brief has a single servo, which can't steer on its own; the switch makes adding a second one a one-line change |
| Pins: servo GPIO 13, TTP223 GPIO 4, LED GPIO 2 (on-board) | Validated with the ESP32 pin checker: no flash/strapping conflicts (GPIO 2 warning is fine, it's the on-board LED) |
| `License.nonprofit` passed to flutter_blue_plus `connect()` | flutter_blue_plus 2.x requires a license flag; this is a free personal/testing project. **A commercial product needs a paid flutter_blue_plus license** |
| Scan filter: advertised service UUID **or** name "EggBuddy" | Finds the robot even if one of the two is missing from the advert |
| Own MJPEG parser (finds JPEG `FFD8…FFD9` markers) over `package:http` instead of an MJPEG package | No unmaintained dependency; frames are shared with Vision; unit-tested in `test/robot_protocol_test.dart` |
| ESP32-CAM: router mode first, falls back to its own hotspot `EggBuddy-Cam` (192.168.4.1) after 15 s. Stream on port 81 `/stream` | Works at home and anywhere without a router. Default app URL is the hotspot address; change it with the ✎ button |
| `android:usesCleartextTraffic="true"` | The ESP32-CAM only speaks plain HTTP on the local network |
| Robot touch events are written to the daily log as "Head pat" | Brief: log every detection event |
| Fixed Flutter template bug: added `org.jetbrains.kotlin.android` plugin to `android/app/build.gradle.kts` | The generated file used a `kotlin {}` block without applying the plugin, so Gradle failed |
