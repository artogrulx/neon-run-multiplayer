#!/bin/sh
# Sends the built game to Steam. You run this yourself: it signs in with your Steamworks account
# (SteamCMD asks for the password and the Steam Guard code; nothing is saved here).
# Usage: ./upload.sh APP_ID WINDOWS_DEPOT_ID LINUX_DEPOT_ID STEAM_USERNAME
set -eu
[ $# -eq 4 ] || { echo "usage: $0 APP_ID WINDOWS_DEPOT_ID LINUX_DEPOT_ID STEAM_USERNAME"; exit 1; }
for n in "$1" "$2" "$3"; do
  case "$n" in ''|*[!0-9]*) echo "IDs are numbers: $n"; exit 1;; esac
done
here=$(cd "$(dirname "$0")" && pwd)
out="$here/../build/steam"
for f in "$out/windows/CityRun3D.exe" "$out/linux/CityRun3D.x86_64"; do
  [ -f "$f" ] || { echo "missing $f - export the two Steam presets first (see STEAM.md)"; exit 1; }
done
mkdir -p "$out/scripts" "$out/output"
cp "$here/../installer/LICENSES.txt" "$out/windows/"
cp "$here/../installer/LICENSES.txt" "$out/linux/"
version=$(sed -n 's/.*"version": *"\([0-9.]*\)".*/\1/p' "$here/../version.json")
cat > "$out/scripts/app_build.vdf" <<VDF
"appbuild"
{
	"appid" "$1"
	"desc" "City Run 3D $version"
	"buildoutput" "$out/output/"
	"contentroot" "$out/"
	"depots"
	{
		"$2" { "FileMapping" { "LocalPath" "windows/*" "DepotPath" "." "recursive" "1" } }
		"$3" { "FileMapping" { "LocalPath" "linux/*" "DepotPath" "." "recursive" "1" } }
	}
}
VDF
steamcmd +login "$4" +run_app_build "$out/scripts/app_build.vdf" +quit
echo "Uploaded. Open Steamworks > your app > SteamPipe > Builds and set the new build live."
