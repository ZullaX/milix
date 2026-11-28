#!/bin/bash
set -euo pipefail

: "${MILIX_SPARKLE_DIR:?Sparkle distribution is required}"
: "${MILIX_SPARKLE_PRIVATE_KEY:?Sparkle signing key is required}"
swift "$(dirname "$0")/verify_sparkle_keys.swift"
release_url=${1:?Specify the release download URL}
dist=${2:-dist}
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT

for arch in arm64 x86_64; do
    archive_dir="$staging/$arch"
    appcast="appcast-$arch.xml"
    mkdir -p "$archive_dir"
    cp "$dist/Milix-$arch.dmg" "$archive_dir/"
    printf '%s\n' "$MILIX_SPARKLE_PRIVATE_KEY" |
        "$MILIX_SPARKLE_DIR/bin/generate_appcast" --ed-key-file - --maximum-deltas 0 \
        --download-url-prefix "$release_url/" -o "$archive_dir/$appcast" "$archive_dir"
    test -s "$archive_dir/$appcast"
    cp "$archive_dir/$appcast" "$dist/"
done
