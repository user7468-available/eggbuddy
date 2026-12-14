#!/bin/bash
# Copies the Google ML Kit model resource bundles into the built iOS app.
#
# Why: the google_mlkit_* plugins pull ML Kit from Swift Package Manager
# (d-date/google-mlkit-swiftpm), and SwiftPM cannot ship resource bundles.
# Without these bundles ML Kit throws as soon as pose or face detection runs,
# and the app closes (Vision -> Start on iPhone).
#
# Usage: ios/scripts/add_mlkit_bundles.sh [path/to/Runner.app]
# The wrapper version must match the one the plugins depend on (see
# google_mlkit_*'s Package.swift): currently 9.0.3.
set -euo pipefail

APP_DIR="${1:-build/ios/iphoneos/Runner.app}"
VERSION="9.0.3"
BASE="https://github.com/d-date/google-mlkit-swiftpm/releases/download/${VERSION}"

# bundle name : sha256 of the release zip
BUNDLES=(
  "GoogleMVFaceDetectorResources:a81acdd21b76228981f6332b0e7f2166e297528d756fb0099d98930d58eb51c3"
  "MLKitPoseDetectionFastResources:dd5cb8e739e2666a3b7ec59799eb06188189d55ad1890037981aa5a94e9dadb9"
  "MLKitPoseDetectionAccurateResources:d340b39a727b51d78c036b7199b83913cab4b752ea4035c4f7ed09ddc2dbf086"
  "MLKitPoseDetectionCommonResources:f7d97a24e5b27472e55013d7133c724f217b0bc25065fb59287ea94c7ea146ea"
  "MLKitXenoResources:19497565bc3aa35be2aafd4571b64cf001b6d8624768c3a8770af9db9f49ac40"
)

if [ ! -d "$APP_DIR" ]; then
  echo "App not found: $APP_DIR (run flutter build ios first)" >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

sha256() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

for entry in "${BUNDLES[@]}"; do
  name="${entry%%:*}"
  want="${entry##*:}"
  zip="$TMP/${name}.zip"
  curl -fsSL --retry 3 -o "$zip" "${BASE}/${name}.bundle.zip"
  got="$(sha256 "$zip")"
  if [ "$got" != "$want" ]; then
    echo "Checksum mismatch for ${name}: got ${got}, want ${want}" >&2
    exit 1
  fi
  rm -rf "${APP_DIR}/${name}.bundle"
  unzip -q -o "$zip" -d "$APP_DIR"
  test -d "${APP_DIR}/${name}.bundle"
  echo "added ${name}.bundle"
done
