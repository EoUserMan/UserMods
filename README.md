# UserMods

UserMods is EoUser's Android companion app for organizing Among Us mod profiles and preparing supported local files.

## Version 2.1.0

- Full black-and-white interface refresh.
- VCR OSD Mono is the interface font.
- Navigation: Perfis, Mods, Optimizar and Logs.
- The regular UserMods email/password login has been removed.
- Among Us sign-in remains controlled by the active Google Play Games profile and by Among Us itself.
- The account screen opens the official Innersloth account-linking page for **Merge Google Play**.
- UserMods does not collect Google credentials, import account-session URLs, or store account tokens.
- Supabase account and CC features are disconnected from the app while the backend is offline.

## Among Us account flow

Among Us attempts to sign in using the platform profile active on the device. UserMods can check whether the official game package is installed and open the game, but it cannot verify the account's server-side login state.

To link platform accounts, close the game and use the official page: https://accounts.innersloth.com/?store=google. Choose **Merge Google Play**, complete the provider flow on the Innersloth page, then reopen Among Us and check the account indicator in the game.

UserMods never asks for a Google password or accepts copied session tokens.

## Android and mod-loading limitations

- UserMods opens the official Among Us installation; it does not duplicate the game or silently install another copy.
- Imported DLLs are stored as files only. They are not executed by the import screen.
- BepInEx ZIP preparation validates and extracts local files; it does not guarantee that a runtime is compatible with the current game build.
- Optimization switches are local app preferences and do not promise FPS gains or change Android system settings.
- Game account state is ultimately controlled by Among Us and the active platform account.

## Backend

The app does not initialize Supabase or make account/CC requests. The \`supabase/\` directory remains in the repository as project history for a possible future reactivation.

## Build

The GitHub Actions workflow Build Android APK installs Flutter dependencies, analyzes the Dart sources, runs Flutter tests, builds a release APK, and uploads the versioned artifact.
