#!/bin/bash
set -euo pipefail

project=$(cd "$(dirname "$0")/.." && pwd)
cd "$project"

output=${1:-"$project/dist/Milix-${MILIX_BUILD_ARCH:-$(uname -m)}.dmg"}
if [[ "$output" != /* ]]; then output="$project/$output"; fi
if [[ "$output" != *.dmg || -e "$output" || -L "$output" ]]; then
    echo "Choose a new .dmg output path: $output" >&2
    exit 1
fi

mkdir -p "$(dirname "$output")"
stage=$(mktemp -d "$(dirname "$output")/.milix-dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT

payload="$stage/payload"
mkdir "$payload"
MILIX_INSTALLER_ID="$(uuidgen)" "$project/scripts/build_app.sh" "$payload/Milix.app"
ln -s /Applications "$payload/Applications"
cp "$project/Resources/Installer.ds_store" "$payload/.DS_Store"

image="$stage/Milix.dmg"
hdiutil create -volname Milix -srcfolder "$payload" -fs HFS+ -format UDZO "$image"
hdiutil verify "$image"
mv -n "$image" "$output"
if [[ -e "$image" ]]; then
    echo "Output appeared during build: $output" >&2
    exit 1
fi
printf '%s\n' "$output"
