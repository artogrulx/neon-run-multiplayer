# City Run 3D on Steam

The Steam version is the same game with its own updater switched off, because Steam updates it.

## What only you can do

1. Join Steamworks (partner.steamgames.com), agree to Valve's terms, and pay the app fee.
2. Create the app. Note the **App ID** and make two depots: one for Windows, one for Linux / Steam Deck.
3. Fill in the store page and pass Valve's review.

## Build

From the `native` folder, with Godot 4.8 and its export templates:

    mkdir -p build/steam/windows build/steam/linux
    godot --headless --export-release "Windows Steam" build/steam/windows/CityRun3D.exe
    godot --headless --export-release "Linux Steam" build/steam/linux/CityRun3D.x86_64

## Upload

Install SteamCMD, then:

    steam/upload.sh APP_ID WINDOWS_DEPOT_ID LINUX_DEPOT_ID your_steam_username

## Settings to choose in Steamworks

- **Launch options**: Windows runs `CityRun3D.exe`; Linux + SteamOS runs `CityRun3D.x86_64`.
- **Controller**: full controller support, default configuration "Gamepad". With Steam Input on, the
  PlayStation light bar is handled by Steam, not the game.
- **Steam Cloud** (Auto-Cloud): root `WinAppDataRoaming`, subfolder `CityRun3D-native`, pattern `save.json`,
  with a root override to `LinuxXdgDataHome` for Linux.
- **Steam Deck**: typing (player name, chat, ideas) uses the Deck keyboard: press Steam + X.

## Not included yet

Achievements, leaderboards and Steam friends need the Steamworks SDK (for Godot: the GodotSteam
plugin). That is a separate download and more work.
