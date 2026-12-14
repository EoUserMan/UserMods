# UserMods

UserMods is EoUser's mod library and companion app. Development starts with Android; the project is built with Flutter so a Windows desktop version can be added later.

## First version

- Android launcher display name: **UserMods** (the Dart package identifier remains lowercase as required by Flutter)\n- Home screen and app navigation
- Initial library entries: **OnePlayer** and **Color**
- File import picker for DLL, ZIP and APK files
- Optimization settings for the UserMods app
- GitHub Actions workflow to build a release APK

## Important platform notes

- A Windows `.dll` cannot be loaded or executed directly by Android. The Android app only records the selected file in its current import list; it does not execute it.
- APK installation is controlled by Android and requires the user's confirmation and system permissions.
- Optimization controls in this starter are app-level preferences only. They do not claim to clean other apps' memory, change Android system settings, or guarantee higher game FPS.
- Actual mod installation and runtime support must be implemented separately for each game, Android version, and mod format.

## Android mod loading status

- The FusionCore Bootstrap receives the active profile's built-in mod selections and the imported DLL file paths from UserMods.
- Imported files are copied into the game's `BepInEx/plugins` directory during Bootstrap preparation. Only files inside UserMods' private imported-mods folder are accepted; filenames and file sizes are checked, and non-managed/Windows-native DLLs are rejected.
- Imported DLLs are registered with FusionCore's integrity allow-list so the runtime does not treat those explicitly imported plugins as unexpected files.
- The loader checks that an imported DLL is a managed PE/.NET assembly. This is only a format check: it does **not** prove that a plugin is compatible with Android, BepInEx, IL2CPP, or the installed Among Us version.
- OnePlayer and Color appear as selectable profile options, but this repository currently does not contain their Android-compatible plugin DLLs. The Bootstrap logs these selections as unavailable instead of pretending they loaded. Their actual binaries and version compatibility must be supplied and validated before those two built-in mods can run.
- Runtime diagnostics use the existing Android Logcat and FusionCore/BepInEx log collection. Look for the `UserModsMods` tag and `USERMODS_PLUGIN_INSTALLED` entries.

## Build

The GitHub Actions workflow **Build Android APK** generates the Android platform project, analyzes the Flutter code, builds a release APK, and uploads it as an artifact.


## Profile, creator applications and account status

- The profile includes a visual verification badge and two-tone creator-tag preview.
- The creator application form validates the submitted fields locally. A real submission queue, Google/Starlight authentication, account sessions, and the EoUser Host+ administration panel require a secured backend and credentials; they are not activated by this client-only build.
- The Friend ID currently prefilled in the form is the owner-provided value `closesense#5474`. This does not itself grant verified or administrator privileges.
- The verification badge and creator tags are intended to be exclusive to UserMods and must be returned by the trusted UserMods service after account authentication.

## Android limitations and next integrations

- Android does not allow an ordinary app to duplicate another app's private data or silently create a second full installation. Among Us detection and any supported launch/integration need a separate Android implementation; the app must not claim to clone the game until this is technically supported.
- UserMods can collect its own Flutter/app crash diagnostics. It cannot reliably intercept another app's private crash logs without OS-supported access.
- The optimization screen currently controls UserMods preferences only. Device-wide or game-level optimization requires specific Android APIs and permissions and must not be represented as a guaranteed FPS boost.
- Imported DLL files are stored as files only; Windows DLL execution is not supported on Android.
