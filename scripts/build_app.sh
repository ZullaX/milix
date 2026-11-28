#!/bin/bash
set -euo pipefail

project=$(cd "$(dirname "$0")/.." && pwd)
cd "$project"

output=${1:-"$project/dist/Milix.app"}
if [[ "$output" != /* ]]; then output="$project/$output"; fi
if [[ "$output" != *.app || -e "$output" || -L "$output" ]]; then
    echo "Choose a new .app output path: $output" >&2
    exit 1
fi

installer_id=${MILIX_INSTALLER_ID:-}
if [[ -n "$installer_id" && ! "$installer_id" =~ ^[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}$ ]]; then
    echo "MILIX_INSTALLER_ID must be a UUID" >&2
    exit 1
fi

scratch=${TILIX_SWIFT_SCRATCH_PATH:-"$project/.build"}
build_args=(-c release --scratch-path "$scratch")
if [[ -n "${MILIX_BUILD_ARCH:-}" ]]; then
    case "$MILIX_BUILD_ARCH" in
        arm64|x86_64) build_args+=(--triple "$MILIX_BUILD_ARCH-apple-macosx13.0") ;;
        *) echo "MILIX_BUILD_ARCH must be arm64 or x86_64" >&2; exit 1 ;;
    esac
fi
swift build "${build_args[@]}" --product Milix
bin=$(swift build "${build_args[@]}" --show-bin-path)

mkdir -p "$(dirname "$output")"
stage=$(mktemp -d "$(dirname "$output")/.milix-build.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Milix.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/Milix" "$app/Contents/MacOS/Milix"
for module in Milix_Milix Milix_MilixCore SwiftTerm_SwiftTerm; do
    ditto "$bin/$module.bundle" "$app/Contents/Resources/$module.bundle"
done
cp Resources/AppIcon.icns Resources/AppIcon.LICENSE LICENSE "$app/Contents/Resources/"
cp "Vendor/SwiftTerm/LICENSE" "$app/Contents/Resources/SwiftTerm.LICENSE"
cp "Vendor/SwiftTerm/Sources/CPcre2/LICENSE" "$app/Contents/Resources/PCRE2.LICENSE"
cp "Vendor/SwiftTerm/UNICODE-LICENSE" "$app/Contents/Resources/Unicode.LICENSE"

version=$(sed -nE 's/.*applicationVersion = "([0-9]+\.[0-9]+\.[0-9]+)-macOS\.([0-9]+)".*/\1 \2/p' Sources/MilixCore/Constants/Constants.swift)
read -r short_version build_version <<< "$version"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Milix Session</string>
      <key>CFBundleTypeRole</key><string>Editor</string>
      <key>LSHandlerRank</key><string>Owner</string>
      <key>LSItemContentTypes</key><array><string>com.gexperts.tilix-session</string></array>
    </dict>
  </array>
  <key>UTExportedTypeDeclarations</key>
  <array>
    <dict>
      <key>UTTypeIdentifier</key><string>com.gexperts.tilix-session</string>
      <key>UTTypeDescription</key><string>Milix Session</string>
      <key>UTTypeConformsTo</key><array><string>public.json</string></array>
      <key>UTTypeTagSpecification</key>
      <dict><key>public.filename-extension</key><array><string>tilix</string></array></dict>
    </dict>
  </array>
  <key>CFBundleExecutable</key><string>Milix</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>io.github.milix.Milix</string>
  <key>CFBundleLocalizations</key>
  <array>
$(for catalog in Sources/MilixApp/Resources/Localization/*.lproj; do
    language=${catalog##*/}
    printf '    <string>%s</string>\n' "${language%.lproj}"
done)
  </array>
  <key>CFBundleName</key><string>Milix</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$short_version</string>
  <key>CFBundleVersion</key><string>$build_version</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSServices</key>
  <array>
    <dict>
      <key>NSMenuItem</key><dict><key>default</key><string>Open in Milix</string></dict>
      <key>NSMessage</key><string>openDirectories</string>
      <key>NSPortName</key><string>Milix</string>
      <key>NSSendFileTypes</key><array><string>public.folder</string></array>
      <key>NSRequiredContext</key><dict><key>NSApplicationIdentifier</key><string>com.apple.finder</string></dict>
    </dict>
  </array>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
if [[ -n "$installer_id" ]]; then
    /usr/libexec/PlistBuddy -c "Add :MilixInstallerID string $installer_id" "$app/Contents/Info.plist"
fi
if [[ -n "${MILIX_SPARKLE_PUBLIC_KEY:-}" ]]; then
    : "${MILIX_SPARKLE_DIR:?Sparkle distribution is required}"
    if [[ ! "$MILIX_SPARKLE_PUBLIC_KEY" =~ ^[A-Za-z0-9+/]{43}=$ ]]; then
        echo "Expected a base64 Sparkle public key" >&2
        exit 1
    fi
    arch=${MILIX_BUILD_ARCH:-$(uname -m)}
    case "$arch" in
        arm64|x86_64) ;;
        *) echo "Unsupported update architecture: $arch" >&2; exit 1 ;;
    esac
    mkdir -p "$app/Contents/Frameworks"
    sparkle="$app/Contents/Frameworks/Sparkle.framework"
    ditto "$MILIX_SPARKLE_DIR/Sparkle.framework" "$sparkle"
    cp "$MILIX_SPARKLE_DIR/LICENSE" "$app/Contents/Resources/Sparkle.LICENSE"
    /usr/libexec/PlistBuddy \
        -c "Add :SUFeedURL string https://github.com/ZullaX/milix/releases/latest/download/appcast-$arch.xml" \
        -c "Add :SUPublicEDKey string $MILIX_SPARKLE_PUBLIC_KEY" \
        -c "Add :SURequireSignedFeed bool true" \
        -c "Add :SUVerifyUpdateBeforeExtraction bool true" \
        -c "Add :SUEnableAutomaticChecks bool true" "$app/Contents/Info.plist"
fi
plutil -lint "$app/Contents/Info.plist"
codesign --sign - "$app"
codesign --verify --deep --strict "$app"
mv -n "$app" "$output"
if [[ -e "$app" ]]; then
    echo "Output appeared during build: $output" >&2
    exit 1
fi
printf '%s\n' "$output"
