#!/usr/bin/env bash
# Build a release IPA for TestFlight UI testing (push may stay stubbed).
# Does NOT upload — Ali uploads via Xcode Organizer or `fastlane beta` with ASC secrets.
#
# Usage (from repo root):
#   ./scripts/ios-testflight-build.sh
#   API_BASE_URL=https://your-api.up.railway.app ./scripts/ios-testflight-build.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MOBILE="$ROOT/apps/mobile"
CONFIG="$MOBILE/config/release.json"
EXAMPLE="$MOBILE/config/release.json.example"

if [[ ! -f "$CONFIG" ]]; then
  if [[ -n "${API_BASE_URL:-}" ]]; then
    printf '%s\n' "{" "  \"APP_ENV\": \"release\"," "  \"API_BASE_URL\": \"$API_BASE_URL\"" "}" >"$CONFIG"
    echo "Wrote $CONFIG from API_BASE_URL env."
  else
    echo "Missing $CONFIG"
    echo "Copy $EXAMPLE → config/release.json and set a public HTTPS API_BASE_URL."
    echo "localhost / 10.0.2.2 will NOT work on a physical device or TestFlight."
    exit 1
  fi
fi

# Guard obvious bad defaults
if grep -Eq 'localhost|127\.0\.0\.1|10\.0\.2\.2|friendcrm\.invalid|YOUR-PUBLIC-API' "$CONFIG"; then
  echo "ERROR: $CONFIG still has a non-public / placeholder API_BASE_URL."
  echo "Deploy the API (docs/api-hosting.md) or set a reachable HTTPS URL, then rebuild."
  exit 1
fi

cd "$MOBILE"
flutter pub get

# Ensure CocoaPods installs FlutterFire (firebase_core) before Archive / IPA.
# Missing this step → Module 'firebase_core' not found in GeneratedPluginRegistrant.m
if [[ ! -f ios/Podfile ]]; then
  echo "ERROR: ios/Podfile missing — cannot install firebase_core / other plugins."
  exit 1
fi
(
  cd ios
  if command -v pod >/dev/null 2>&1; then
    pod install
  else
    echo "WARNING: CocoaPods (pod) not on PATH. flutter build ipa will try to install pods."
  fi
)

# No GoogleService-Info.plist required for UI TestFlight (push stubbed).
flutter build ipa --release --dart-define-from-file=config/release.json

echo
echo "IPA (if signing succeeded): $MOBILE/build/ios/ipa/"
echo "If archiving in Xcode: open $MOBILE/ios/Runner.xcworkspace (not .xcodeproj)"
echo "Next: upload with Xcode Organizer or cd ios && fastlane beta"
echo "Checklist: docs/testflight.md"
