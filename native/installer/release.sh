#!/bin/sh
# Makes what the server offers: ../native-dist/game.pck and version.json (the update), and the installer.
# First raise the number in version.json (and in export_presets.cfg). Players get the update only after
# you commit native-dist and push it to the server.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
native=$(dirname "$here")
godot=${GODOT:-godot}
out="$native/../native-dist"
mkdir -p "$out"
"$godot" --headless --path "$native" --export-pack "Linux" "$out/game.pck"
cp "$native/version.json" "$out/version.json"
# the download on the main page, if the installer for this number has been built
version=$(sed -n 's/.*"version": *"\([0-9.]*\)".*/\1/p' "$native/version.json")
setup="$native/build/CityRun3D-Setup-$version.exe"
[ -f "$setup" ] && cp "$setup" "$out/CityRun3D-Setup.exe" && echo "Installer copied"
echo "Ready: $(cat "$out/version.json")"
