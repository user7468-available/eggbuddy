# Setup issues (from `flutter doctor -v`, 2026-12-01)

| Issue | Status | Fix |
|---|---|---|
| **Android SDK not found** | â³ You're installing Android Studio | 1. Install Android Studio â†’ Standard setup (downloads the SDK). 2. SDK Manager â†’ SDK Tools â†’ tick **Android SDK Command-line Tools**. 3. Run `flutter doctor --android-licenses` and accept all. |
| No Java (JDK) | âœ… Fixed | Installed Microsoft OpenJDK 21 with `winget install Microsoft.OpenJDK.21`. Android Studio also bundles its own JDK, which Flutter prefers. |
| Visual Studio install incomplete | âšª Ignore | Only needed for Windows desktop apps, not Android. Fix later via Visual Studio Installer â†’ "Desktop development with C++" if ever needed. |
| No Android phone in `flutter devices` | â³ | Phone: Settings â†’ About â†’ tap *Build number* 7Ã— â†’ Developer options â†’ **USB debugging** on. Plug in, accept the "Allow USB debugging" prompt, run `flutter devices`. |

Android SDK found and `flutter build apk --debug` now succeeds (Gradle installed SDK Platform 37 and CMake itself).
`flutter analyze` and `flutter test` work without it and are run after every phase.
