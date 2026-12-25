#!/bin/sh
# Builds build/CityRun3D.exe and the installer build/CityRun3D-Setup-<version>.exe.
# Needs Godot 4.8 with its export templates, and NSIS. Set GODOT / MAKENSIS if they are not on the PATH.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
native=$(dirname "$here")
godot=${GODOT:-godot}
makensis=${MAKENSIS:-makensis}
version=$(sed -n 's/.*"version": *"\([0-9.]*\)".*/\1/p' "$native/version.json")
mkdir -p "$native/build"
"$godot" --headless --path "$native" --export-release "Windows Desktop" "$native/build/CityRun3D.exe"
cd "$here"
"$makensis" -V2 -DVERSION="$version" installer.nsi
ls -l "$native/build/CityRun3D-Setup-$version.exe"
