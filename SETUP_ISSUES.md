# Setup issues (from `flutter doctor -v`, 2026-12-01)

| Issue | Status | Fix |
|---|---|---|
| Android SDK not found | ✅ Fixed | Android Studio installed; SDK at `%LOCALAPPDATA%\Android\Sdk`. Gradle installed SDK Platform 37 and CMake by itself during the first build. |
| **cmdline-tools component is missing** | ⏳ To do | Android Studio → More Actions → **SDK Manager** → *SDK Tools* tab → tick **Android SDK Command-line Tools (latest)** → Apply. Then run `flutter doctor --android-licenses` and answer `y` to all. Builds already work without it, but `flutter doctor` stays yellow. |
| No Java (JDK) | ✅ Fixed | Installed Microsoft OpenJDK 21 with `winget install Microsoft.OpenJDK.21`. Android Studio also bundles its own JDK, which Flutter prefers. |
| Visual Studio install incomplete | ⚪ Ignore | Only needed for Windows desktop apps, not Android. Fix later via Visual Studio Installer → "Desktop development with C++" if ever needed. |
| No Android phone in `flutter devices` | ⏳ To do | Phone: Settings → About → tap *Build number* 7× → Developer options → **USB debugging** on. Plug in, accept the "Allow USB debugging" prompt, run `flutter devices`. |

`flutter build apk --debug` succeeds → `build/app/outputs/flutter-apk/app-debug.apk`.
`flutter analyze` (no issues) and `flutter test` (29 passing) were run after every phase.
