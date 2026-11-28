# Building and releasing Milix

## Build

Use Xcode and Swift 6 on macOS.

```bash
./scripts/build_app.sh
./scripts/build_dmg.sh
```

Each script accepts a new output path. The default destination is `dist/`. The app builder packages resources and licenses and applies an ad hoc signature. The DMG builder adds the Applications shortcut, Finder layout, and installer identifier. SwiftPM packages the Metal shader source for SwiftTerm to compile when it initializes the Metal renderer. Set `TILIX_SWIFT_SCRATCH_PATH` to change the build directory.

To cross-build an Intel DMG on Apple Silicon:

```bash
MILIX_BUILD_ARCH=x86_64 ./scripts/build_dmg.sh
```

Supported values are `arm64` and `x86_64`. By default the scripts target the architecture of the current process. Running an Intel build on Apple Silicon requires Rosetta.

## Verify a disk image

```bash
image="dist/Milix-$(uname -m).dmg"
hdiutil verify "$image"
mount_dir=$(mktemp -d)
hdiutil attach -readonly -nobrowse -mountpoint "$mount_dir" "$image"
codesign --verify --deep --strict "$mount_dir/Milix.app"
"$mount_dir/Milix.app/Contents/MacOS/Milix" --version
readlink "$mount_dir/Applications"
hdiutil detach "$mount_dir"
```

For interactive verification, copy Milix into Applications and launch it while the original image is mounted. Check installer cleanup, PTY startup, the `.tilix` file association, and the **Open in Milix** Finder service.

## Publish

[GitHub Actions](../.github/workflows/ci.yml) runs Swift tests on branch pushes, pull requests, version-tag pushes, and manual runs. A version-tag push that passes tests builds and verifies both DMGs, then publishes the DMGs, checksums, and eligible Sparkle feeds. Tags such as `v0.3.0-rc.1` publish prereleases. A rerun preserves an existing release.

1. Update and commit the version in [Constants.swift](../Sources/MilixCore/Constants/Constants.swift). Match the tag's numeric version and increment the build number after `-macOS.` for every release. For example, `v0.3.0` could use `0.3.0-macOS.4` after build 3.
2. Run the [GUI tests](debugging.md#targeted-tests) in an active macOS session. CI runs the standard test suite. AppKit and Keychain smoke tests need separate opt-in.
3. Push the commit and a tag pointing to that commit. Verify the workflow in **Actions** and the assets in **Releases**.

```bash
git tag -a v0.3.0 -m 'Milix v0.3.0'
git push --atomic origin main refs/tags/v0.3.0
```

## Sparkle updates

The stable signing keys are already configured for the Milix repository. A stable tag automatically publishes both signed feeds under the latest release and links each feed to the matching tagged DMG. Preserve the existing keys across releases. `CFBundleVersion` must increase for Sparkle to offer an update.

Users install the first Sparkle-enabled build manually and can then choose **Milix → Check for Updates…** or enable background downloads with installation on quit. Installation and relaunch end live PTY processes. Save your work and close remote sessions before restarting.

For a separate repository, generate a pair with [Sparkle's tools](https://sparkle-project.org/documentation/). Set the Actions variable `MILIX_SPARKLE_PUBLIC_KEY` and the secret `MILIX_SPARKLE_PRIVATE_KEY`. Use the base64 export of a 32-byte private seed and keep a backup outside the repository. CI verifies the pinned Sparkle archive and sends the private key to the signing tool through standard input.

The public builds use ad hoc signing. Apple Developer ID signing and notarization are needed for distribution without the corresponding Gatekeeper warnings.
