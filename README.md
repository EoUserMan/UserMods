# UserMods

UserMods is EoUser's Android companion app for organizing Among Us mod profiles and preparing supported local files.

## Version 2.0.0

- Complete black-and-white interface redesign.
- VCR OSD Mono is used as the application interface font.
- Main navigation: Perfis, Mods, Optimizar and Logs.
- Among Us account flow follows the official Innersloth Google Play account-linking process.
- Shared account-session links are stored in Android secure storage; the app only reads their expiry metadata and does not claim server-side token validation.
- Email/password UserMods login removed.
- Supabase integration disconnected from the app so a paused project does not block startup.
- CC membership and cloud account operations remain unavailable while the backend is paused.

## Account flow

Among Us handles platform sign-in through the Google Play profile active on the device. The UserMods account screen opens the official Innersloth account-management page. After choosing **Merge Google Play**, the user shares the resulting link with UserMods. The app accepts links only from accounts.innersloth.com, stores the received link using secure storage, and displays the expiry value if it can be read.

The expiry display is informational. It is not a cryptographic or server-side validation of the Innersloth session. UserMods does not ask for or store a Google password.

## Android and mod-loading limitations

- UserMods opens the official Among Us installation; it does not duplicate the game or silently install another copy.
- Imported DLLs are stored as files only. They are not executed by the import screen.
- BepInEx ZIP preparation validates and extracts local files; it does not guarantee that a runtime is compatible with the current game build.
- Optimization switches are local app preferences and do not promise FPS gains or change Android system settings.
- Game account state is ultimately controlled by Among Us and the active platform account.

## Build

The GitHub Actions workflow Build Android APK installs Flutter dependencies, analyzes the Dart sources, runs Flutter tests, builds a release APK, and uploads the versioned artifact.
