# UserMods

UserMods is EoUser's mod library and companion app. Development starts with Android; the project is built with Flutter so a Windows desktop version can be added later.

## First version

- Home screen and app navigation
- Initial library entries: **OnePlayer** and **Color**
- File import picker for DLL, ZIP and APK files
- Optimization settings for the UserMods app
- GitHub Actions workflow to build a release APK

## Important platform notes

- A Windows `.dll` cannot be loaded or executed directly by Android. The Android app only records the selected file in its current import list; it does not execute it.
- APK installation is controlled by Android and requires the user's confirmation and system permissions.
- Optimization controls in this starter are app-level preferences only. They do not claim to clean other apps' memory, change Android system settings, or guarantee higher game FPS.
- Actual mod installation and runtime support must be implemented separately for each game, Android version, and mod format.

## Build

The GitHub Actions workflow **Build Android APK** generates the Android platform project, analyzes the Flutter code, builds a release APK, and uploads it as an artifact.
