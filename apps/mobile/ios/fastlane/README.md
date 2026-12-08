# Fastlane (iOS TestFlight)

Skeleton only — upload requires Ali’s Apple Developer team + App Store Connect API key.

```bash
cd apps/mobile
cp config/release.json.example config/release.json
# edit API_BASE_URL to your public HTTPS API

cd ios
# optional: bundle install (add Gemfile when you pin fastlane locally)
fastlane build_ipa   # IPA only
fastlane beta        # IPA + TestFlight upload
```

Required secrets are listed in [`docs/testflight.md`](../../../../docs/testflight.md).

Optional: copy `../ExportOptions.plist.example` → `../ExportOptions.plist` (gitignored) when you need a custom export team / method. `flutter build ipa` works without it for Automatic signing.
