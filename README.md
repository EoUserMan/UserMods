# UserMods

UserMods is EoUser's Android companion app for organizing Among Us mod profiles, managing local preferences, and connecting to supported EoUser services.

## Version 2.3.0

- Black-and-white interface with VCR OSD Mono typography.
- Main navigation: Painel, Perfis, Mods, Optimizar and Logs.
- A dedicated game-control panel with FPS preference, input-mode preference, mouse sensitivity, control scale and interface preferences.
- Keyboard and mouse modes: Ligado, Automático (default) and Desligado.
- Android input-device detection for physical keyboards and mice.
- A settings screen with 50 local preferences plus the extra "Abrir sala para jogar comigo" switch.
- Optional EoUser-BR integration with connection checks, public profile lookup, disable and remove controls.
- Official Google Play account handoff based on the Starlight flow.

## Google Play account handoff

1. Open the account screen in UserMods.
2. Open the official Innersloth account page.
3. Choose **Merge Google Play** and complete the provider flow.
4. Use the browser's **Share** action and select **UserMods**.
5. UserMods validates that the shared URL uses HTTPS and the exact `accounts.innersloth.com` host, then stores the received link in Android secure storage.

UserMods never asks for a Google password. Saving the shared link follows the Starlight handoff experience, but this app does not claim to verify that the Among Us session is still valid or independently prove ownership of a Friend Code.

## EoUser-BR integration

The integration currently uses the published API base URL:

`https://eouser-br.duckdns.org:20991/siteapi`

It supports:
- `GET /health` to check the API service.
- `GET /profiles/{friendCode}` to retrieve a public profile.

The integration can be disabled or removed from this device. Removing it clears only the local integration preference and saved Friend Code; it does not delete portal accounts or server data.

The current API does not yet expose the queue, real-time queue chat, room-announcement, moderation, or push-notification endpoints required by the full "Jogar comigo" feature. These services must be added to the EoUser-BR backend before those actions can work for all players.

## Android and game-control limitations

- FPS, mouse, HUD and control values in the panel are saved as UserMods preferences. They are not silently written into Among Us settings.
- The keyboard/mouse selector is saved locally, and Android can detect connected physical input devices. Forcing the game's own input mode requires a compatible in-game integration.
- The app can open the official Among Us installation, but automatic entry into a specific lobby still requires a supported game-side join mechanism and a reliable success signal.
- Imported DLLs are stored as files only. They are not executed by the import screen.
- BepInEx ZIP preparation does not guarantee that a runtime is compatible with the current game build.
- Optimization switches do not promise FPS gains or change Android system settings.

## Backend security

The app does not embed service-role keys or server passwords. A Friend Code is an identifier, not proof of ownership and not an administrator credential. Private actions require server-side authentication and authorization.

## Build

GitHub Actions runs Dart analysis, Flutter tests, builds a release APK and uploads a versioned artifact.
