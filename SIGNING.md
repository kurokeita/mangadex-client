# Signing & Distribution

## Status

Release builds are **unsigned** (ad-hoc, "Sign to Run Locally"). This is a
personal-use macOS tool; `scripts/build-dmg.sh` and CI produce a DMG attached to
GitHub Releases without a Developer ID certificate. Because it is unsigned,
macOS Gatekeeper warns on first launch. The steps below let you run it; they are
safe for builds you downloaded from this project's Releases.

## macOS — first launch

An unsigned, un-notarized `.app` downloaded from the internet is quarantined.
macOS may say the app is *"damaged and can't be opened"* or *"cannot be opened
because the developer cannot be verified."* This is the quarantine flag, **not**
a corrupted download.

Either:

- **Right-click → Open** (once), then confirm in the dialog. macOS remembers the choice.

or, if that dialog does not appear, remove the quarantine attribute:

```bash
xattr -dr com.apple.quarantine "MangaDexDownloader.app"
```

Then open it normally.

## Future — signing & notarization (not enabled)

To ship signed builds, add the certificate and credentials as GitHub Actions
secrets and wire these steps into `.github/workflows/macos.yml` after the DMG
build.

```bash
codesign --deep --force --options runtime \
  --sign "Developer ID Application: <NAME> (<TEAMID>)" "dist/MangaDexDownloader.app"
xcrun notarytool submit "MangaDexDownloader-<VERSION>.dmg" \
  --apple-id "<APPLE_ID>" --team-id "<TEAMID>" --password "<APP_SPECIFIC_PASSWORD>" --wait
xcrun stapler staple "dist/MangaDexDownloader-<VERSION>.dmg"
```

Requires an Apple Developer ID Application certificate and an app-specific
password (both stored as CI secrets).
