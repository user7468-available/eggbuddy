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

## Phase 3 – Vision

| Decision | Why |
|---|---|
| All vision is on-device ML Kit (pose `base` model in stream mode + face detection with classification) | Free, offline, private — no video leaves the phone |
| Input: phone camera (NV21 frames) **or** ESP32-CAM frames (JPEG written to a temp file → `InputImage.fromFilePath`) | ML Kit on Android can't take JPEG bytes directly. Only the newest frame is processed (frames are dropped while busy) |
| Face detection runs on every 3rd frame | Saves battery; mood changes slowly anyway |
| Vision logic is pure Dart in `pose_logic.dart` | Unit-tested without a phone (`test/pose_logic_test.dart`) |
| Exercises: **sit-to-stand / squat** (knee angle 155°→110°) and **arm raises** (shoulder angle ≥140°) with hysteresis | Safe, common exercises for older adults. Shallow squats aren't counted and get "bend a little more" |
| Form tips: squat lean (torso tilt >50°), arm raise bent elbows (<140°) or uneven arms (>35° apart). Spoken aloud with on-device TTS (can be switched off) | Brief asks for form feedback; voice helps users who can't watch the screen |
| **Fall detection is a heuristic**: (A) hips drop >25 % of image height in <1 s then lying/low for 1.5 s, or (B) lying (torso >65°) for 4 s. Big "Are you okay?" dialog; answer is logged | No free on-device fall model exists. ⚠️ Testing feature, not a medical alarm. No SMS/calls (would need paid services) |
| **Mood** = estimate from ML Kit smile + eyes-open + head pitch: Happy / Calm / Sleepy / A bit down. Logged once stable for 5 s, same mood at most every 10 min | ML Kit has no emotion model; this is honest about what it can see and avoids flooding the log |
| **Hand-gesture commands use body pose, not finger tracking**: both hands up = Stop, one hand up = Come forward, left/right arm out = Turn, both arms out (T-pose) = Wiggle; hold 1 s, 2.5 s cooldown | ML Kit has no free hand-landmark API in Flutter. Arm signals are bigger and easier for elderly users anyway. "Left/right" = the person's own left/right |
| Robot wiggles every 5 reps and when activities finish; robot stops on a fall alert | Makes the robot feel part of the exercise |
| Phone camera turns off when leaving the Vision tab | Battery + privacy |

## Phase 4 – Daily log

| Decision | Why |
|---|---|
| Every detection (rep, mood, gesture, fall, head pat, finished activity) is a row in `detection_events` with type, label, confidence, source, time, JSON meta | One table → easy timeline, charts and a later Firebase move |
| Day view = 24 hourly bars, week view = Mon–Sun bars, stacked by event type; mood pie; summary tiles | Glanceable for elderly users and carers |
| Log screen refreshes live via the repository's `changes` stream | New events appear without pulling to refresh |
| "Clear my whole log" asks for confirmation | Irreversible |

## Phase 5 – Activities

| Decision | Why |
|---|---|
| Gemini via plain REST (`generativelanguage.googleapis.com/v1beta`, `x-goog-api-key` header), default model **`gemini-2.5-flash`**, overridable with `GEMINI_MODEL` in `env/.env` | No extra SDK; the model name can change without a rebuild of code if Google renames it |
| One call returns a 3-activity plan as strict JSON (`responseMimeType: application/json`), validated field by field; bad items are dropped and missing kinds filled from the offline bank | AI output can never break the UI |
| Time-of-day rule: morning = exercise first, afternoon = memory game first, evening/night = question first and **calm** exercises | Brief: AI picks by time of day. Same rule is used offline |
| History sent to the AI: last 15 activity titles (to avoid repeats), completed counts per kind, average memory score (≥80 % → 5–6 words), top mood and exercise reps this week | Brief: picks based on the user's history. No name/IDs beyond the first name |
| AI plan cached per user + part of day; "refresh" button forces a new one | Free-tier quota is small |
| Fallback to offline bank on: no key, no internet, timeout (20 s), 4xx/5xx, unparsable reply. The page says why ("No internet — using offline picks") | Brief: offline fallback |
| Offline bank: 26 questions, 8 memory word sets, 6 chair-based exercise routines | Enough variety for daily testing |
| Optional "Tell EggBuddy" on questions: a typed answer gets a 1–2 sentence warm AI reply (offline: a fixed thank-you) | Makes the daily question feel like a conversation |
| Memory game = study N words (6 s + 2 s/word), then pick them from a shuffled list; score = (right − wrong) / N | Simple, no fiddly card flipping for shaky hands |
| Exercise player: one step at a time, big countdown ring, spoken instructions, pause/next, link to Vision rep counter, "stop if it hurts" note | Guided and safe |
| Finished activities are saved to `activity_records` (history for the AI) **and** logged as events (for the daily log) | |

## Build fixes

| Fix | Why |
|---|---|
| `compileSdk = maxOf(flutter.compileSdkVersion, 37)` in `android/app/build.gradle.kts` | `permission_handler_android` 13.x requires compiling against API 37. Only compile SDK changes; `targetSdk`/`minSdk` stay as before |
| ⚠️ Build warning: `flutter_tts` still applies the Kotlin Gradle Plugin | Works today; a future Flutter version will refuse it. When that happens, upgrade `flutter_tts` (or swap it for another TTS plugin — only `lib/core/speech.dart` uses it) |

## Web preview (for sharing)

| Decision | Why |
|---|---|
| Same Flutter code builds for the web (`flutter build web --release --no-web-resources-cdn`) | One codebase; `--no-web-resources-cdn` bundles CanvasKit + Roboto so nothing loads from Google's CDN |
| Web storage = `PrefsAuthRepository` / `PrefsEventRepository` / `PrefsActivityRepository` (browser localStorage) chosen in `data/providers.dart` with `kIsWeb` | sqflite has no web support. Shows the swappable data layer in action. Data stays in that browser only |
| Password hashing uses `compute` instead of `Isolate.run`; 20 000 PBKDF2 iterations on web (60 000 on Android) | `dart:isolate` isn't available on the web and the hash runs on the page's main thread there. The count is stored with each hash |
| Robot (BLE), ESP32-CAM and Vision (ML Kit) are shown but disabled on the web with a "works in the Android app" note | Web Bluetooth/ML Kit aren't available; an https page can't load the camera's plain-http stream |
| **Gemini is always off on the web, `env/.env` is not loaded, and `assets/env` is stripped from the published copy** | A shared link would expose the API key to anyone. The web preview uses the built-in activity bank |
| Published as a private claude.ai Artifact (share it from the Share menu). `.bin`/`.frag` assets are left out: the web engine reads `AssetManifest.bin.json`, and the two shaders are Android-only effects | Free hosting with no extra account |

## Release APK

| Decision | Why |
|---|---|
| R8 minify/shrink **off** for release (`isMinifyEnabled = false`) | With R8 on, the release APK crashed at start: it stripped classes ML Kit and WorkManager create by reflection. Found by installing the release build on the emulator. Re-enable later with proper keep rules if size matters |
| `flutter build apk --release --split-per-abi`, share the **arm64-v8a** APK | Smaller download; almost every phone from the last ~7 years is arm64. Very old 32-bit phones need the armeabi-v7a file |
| Release is signed with the debug key | Fine for sending to friends to test. Play Store needs a real upload key |
