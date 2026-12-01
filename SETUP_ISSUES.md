# Setup issues (from `flutter doctor -v`, 2026-12-01)

| Issue | Status | Fix |
|---|---|---|
| **Android SDK not found** | ⏳ You're installing Android Studio | 1. Install Android Studio → Standard setup (downloads the SDK). 2. SDK Manager → SDK Tools → tick **Android SDK Command-line Tools**. 3. Run `flutter doctor --android-licenses` and accept all. |
| No Java (JDK) | ✅ Fixed | Installed Microsoft OpenJDK 21 with `winget install Microsoft.OpenJDK.21`. Android Studio also bundles its own JDK, which Flutter prefers. |
| Visual Studio install incomplete | ⚪ Ignore | Only needed for Windows desktop apps, not Android. Fix later via Visual Studio Installer → "Desktop development with C++" if ever needed. |
| No Android phone in `flutter devices` | ⏳ | Phone: Settings → About → tap *Build number* 7× → Developer options → **USB debugging** on. Plug in, accept the "Allow USB debugging" prompt, run `flutter devices`. |

Until the Android SDK is installed, `flutter build apk --debug` cannot run.
`flutter analyze` and `flutter test` work without it and are run after every phase.
