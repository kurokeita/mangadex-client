#!/usr/bin/env bash
set -euo pipefail

# Builds a Release MangaDexDownloader.app (ad-hoc signed) and packages it as a DMG.
# Requires: Xcode 26+, xcodegen.

cd "$(dirname "$0")/.."

BUILD_DIR="build"
DIST_DIR="dist"
APP_NAME="MangaDexDownloader"

echo "==> Generating project"
xcodegen generate

echo "==> Building Release"
xcodebuild \
  -project "${APP_NAME}.xcodeproj" \
  -scheme "${APP_NAME}" \
  -configuration Release \
  -derivedDataPath "${BUILD_DIR}" \
  build

APP_PATH="${BUILD_DIR}/Build/Products/Release/${APP_NAME}.app"
if [[ ! -d "${APP_PATH}" ]]; then
  echo "error: build product not found at ${APP_PATH}" >&2
  exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "${APP_PATH}/Contents/Info.plist" 2>/dev/null || echo 0.0.0)"
DMG_NAME="MangaDexDownloader-${VERSION}.dmg"

echo "==> Staging DMG"
rm -rf "${DIST_DIR}"
STAGE="${DIST_DIR}/stage"
mkdir -p "${STAGE}"
cp -R "${APP_PATH}" "${STAGE}/"
ln -s /Applications "${STAGE}/Applications"

echo "==> Creating ${DMG_NAME}"
hdiutil create \
  -volname "MangaDex Downloader" \
  -srcfolder "${STAGE}" \
  -ov -format UDZO \
  "${DIST_DIR}/${DMG_NAME}"

rm -rf "${STAGE}"
echo "==> Done: ${DIST_DIR}/${DMG_NAME}"
