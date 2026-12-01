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
