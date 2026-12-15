# Ember → TestFlight (UI testing)

Goal: install Ember (formerly Friend CRM) on iPhones via TestFlight for **UI testing**. Push / FCM can stay stubbed. Agents cannot finish App Store Connect upload without Ali’s Apple team, certificates, and ASC API key.

**Bundle ID (locked):** `com.friendcrm.friendCrm`

---

## What’s already in the repo

| Area | Status |
|------|--------|
| Bundle ID in Xcode | `com.friendcrm.friendCrm` |
| Automatic signing style | Set on Runner (Ali must pick **Team** in Xcode) |
| Entitlements | `Runner/Runner.entitlements` (empty — no `aps-environment` yet) |
| Export compliance | `ITSAppUsesNonExemptEncryption = false` in Info.plist |
| Firebase optional | No `GoogleService-Info.plist` required; `PushService` no-ops |
| CocoaPods / FlutterFire | `ios/Podfile` (`platform :ios, '15.0'`, `use_frameworks! :linkage => :static`); Pods xcconfigs included |
| Release API URL | `--dart-define-from-file=config/release.json` (`API_BASE_URL` + `APP_ENV`) |
| Fastlane skeleton | `apps/mobile/ios/fastlane` (`build_ipa`, `beta`) |
| CI skeleton | `.github/workflows/ios-testflight.yml` (manual; needs secrets) |
| Public API host docs | [`api-hosting.md`](./api-hosting.md) (Railway preferred) |

### Gaps only Ali can close

- Apple Developer Program membership + Team ID
- App ID / provisioning (Automatic signing in Xcode is enough for first upload)
- App Store Connect app record + TestFlight testers
- App Store Connect API key (for Fastlane / CI upload)
- Choosing / deploying a **public** API host (or accepting offline UI-only)
- Optional later: Push capability + `GoogleService-Info.plist` + APNs (see [`firebase-setup.md`](./firebase-setup.md))

---

## Ali checklist — Apple (required for TestFlight)

1. **Apple Developer** — enrolled team; note **Team ID** (10 chars).
2. **Xcode → Runner target → Signing & Capabilities**
   - Team: your personal/company team
   - Bundle Identifier: `com.friendcrm.friendCrm`
   - Automatically manage signing: ON
3. **App ID** (developer.apple.com) — ensure `com.friendcrm.friendCrm` exists.  
   - For **UI-only** TestFlight you can leave Push Notifications off (entitlements stay empty).  
   - When enabling FCM later: turn on **Push Notifications**, add `aps-environment` to entitlements, drop in `GoogleService-Info.plist`.
4. **App Store Connect** → **My Apps** → **+** → New App  
   - Platform iOS · Name Ember · Bundle ID `com.friendcrm.friendCrm` · SKU e.g. `friendcrm-ios`
5. **Privacy / compliance** — Info.plist already declares non-exempt encryption = false (standard HTTPS).
6. **Install iOS pods (required once / after plugin changes)** — fixes `Module 'firebase_core' not found`:
   ```bash
   cd apps/mobile
   flutter pub get
   cd ios
   pod install
   ```
   Always open **`ios/Runner.xcworkspace`** (never `Runner.xcodeproj` alone).  
   Real `GoogleService-Info.plist` is **not** required for Archive; push stays stubbed until Firebase is wired.
7. **Confirm AppIcon before Archive** — Xcode → Runner → **Assets → AppIcon** must preview the Ember gold glow on midnight navy (incl. 1024). If you still see empty/Flutter blue, `git pull` and Clean Build Folder. Organizer should say **Ember** (build from `pubspec` `+N`), not a blue-compass **Runner**. The bundle id stays `com.friendcrm.friendCrm`.
8. **Archive (recommended first path — no CI secrets)**  
   ```bash
   cd apps/mobile
   cp config/release.json.example config/release.json
   # set API_BASE_URL to your public HTTPS API (see API checklist below)
   flutter pub get
   cd ios && pod install && cd ..
   flutter build ipa --release --dart-define-from-file=config/release.json
   # or: open ios/Runner.xcworkspace → Product → Archive → Distribute → App Store Connect
   ```
   Helper: `./scripts/ios-testflight-build.sh`
9. **TestFlight** — wait for processing → add internal testers → install on device.
10. **Optional automation** — create App Store Connect **Users and Access → Integrations → App Store Connect API** key (`.p8` + Key ID + Issuer ID). Store as secrets (table below); then `cd apps/mobile/ios && fastlane beta`.

### Required secrets (local env / GitHub Actions / Fastlane)

| Secret | Used by | Notes |
|--------|---------|-------|
| `APPLE_TEAM_ID` | Xcode / Fastlane / CI | 10-character Team ID |
| `APPLE_ID` | Fastlane `Appfile` (optional) | Apple ID email |
| `APP_STORE_CONNECT_API_KEY_ID` | Fastlane `beta` / CI | ASC API Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | Fastlane `beta` / CI | Issuer UUID |
| `APP_STORE_CONNECT_API_KEY_CONTENT` or `_PATH` | Fastlane / CI | `.p8` body (CI: base64) or file path |
| `APP_STORE_CONNECT_API_KEY_IS_BASE64` | Fastlane / CI | `true` when content is base64 |
| `API_BASE_URL` | Release dart-define / CI | Public HTTPS API origin |
| `TESTFLIGHT_CHANGELOG` | Fastlane (optional) | What testers see |

Never commit `.p8`, provisioning profiles, or real `release.json` with production URLs if you treat the host as private — examples stay as `*.example`.

---

## Ali checklist — API host (strongly recommended)

Without a public API, Welcome/Sign-in UI still launches, but login/signup/home will fail on device (Settings may show `api.friendcrm.invalid`).

1. Deploy API + Postgres per [`api-hosting.md`](./api-hosting.md) (Railway click-path — paste JWT secrets only into Railway Variables).
2. Confirm `GET https://<domain>/healthz` → `ok: true` (`push.mode` may be `stubbed`).
3. Write `apps/mobile/config/release.json` (gitignored by default — copy from example):

   ```json
   {
     "APP_ENV": "release",
     "API_BASE_URL": "https://<domain>"
   }
   ```

   Public `*.up.railway.app` URLs are OK to force-commit (`git add -f`) if you want the next Archive to pick them up without local edits. Never put JWT/DB secrets in that file.
4. Confirm `apps/mobile/pubspec.yaml` build number is bumped (e.g. `1.0.0+3`) for the next TestFlight binary.
5. Rebuild IPA so the URL is compiled in (`String.fromEnvironment`). Settings shows `API · release · <url>` for sanity checks.
6. **Do not** use `http://localhost:3000`, `http://10.0.2.2:3000`, or leave `API_BASE_URL` unset in release — devices hit `api.friendcrm.invalid`.

LAN IP (`http://192.168.x.x:3000`) works only on the same Wi-Fi and needs ATS exceptions for cleartext; prefer HTTPS Railway/Fly for TestFlight.

---

## Flutter / dart-define flavors

| File | Purpose |
|------|---------|
| `config/dev.json` | iOS Simulator → `http://localhost:3000` |
| `config/dev.android-emulator.json` | Android emulator → `http://10.0.2.2:3000` |
| `config/staging.json.example` | Staging host template |
| `config/release.json.example` | TestFlight / release host template |

```bash
flutter run --dart-define-from-file=config/dev.json
flutter build ipa --dart-define-from-file=config/release.json
```

`APP_ENV` is informational (`dev` / `staging` / `release`). Full Android productFlavors / Xcode schemes are not required for the first TestFlight.

---

## Fastlane vs Xcode Archive

| Path | When |
|------|------|
| **Xcode Archive / `flutter build ipa`** | First UI TestFlight — fewest moving parts |
| **Fastlane `beta`** | After ASC API key exists |
| **GitHub Actions** | After secrets are in the repo; skeleton currently builds unsigned Flutter iOS and **refuses upload** until signing is wired |

---

## Firebase / push (optional for this goal)

- Do **not** block TestFlight on `GoogleService-Info.plist`.
- FlutterFire pods (`firebase_core`, `firebase_messaging`) **must** still be installed via CocoaPods so Xcode can compile `GeneratedPluginRegistrant.m`. That is compile-time only; runtime init no-ops without the plist.
- App runs UI without Firebase files; Settings → Gentle reminders explains when FCM is missing.
- Wire push later via [`firebase-setup.md`](./firebase-setup.md).

### Troubleshoot: `Module 'firebase_core' not found`

| Cause | Fix |
|-------|-----|
| Missing / stale Pods | `cd apps/mobile && flutter pub get && cd ios && pod install` |
| Opened `.xcodeproj` | Close it; open **`Runner.xcworkspace`** |
| Stale DerivedData | Xcode → Product → Clean Build Folder; delete `ios/Pods` + `ios/Podfile.lock` then `pod install` again |
| Expected `GoogleService-Info.plist` | Not required for UI Archive — do not block on Firebase Console |

---

## Force-update older TestFlight builds

Ember checks `GET /v1/app/version` on cold start. If this install’s build number (`pubspec.yaml` `+N`) is **below** the API’s `ios.minBuildNumber`, the app shows a blocking **Update Ember** screen (no dismiss) and opens TestFlight via `IOS_UPDATE_URL` (default `itms-beta://`).

| Railway / API env | Meaning |
|-------------------|---------|
| `MIN_IOS_BUILD_NUMBER` | Oldest allowed iOS build. `0` = no enforcement (default). |
| `IOS_UPDATE_URL` | URL opened by the Update button (default `itms-beta://`). |

**How to retire old builds**

1. Ship a build that includes the force-update client (this feature).
2. Upload the next TestFlight binary (e.g. `1.0.0+15`).
3. After that build is available to testers, set Railway `MIN_IOS_BUILD_NUMBER=15` and redeploy the API.
4. Older installs open only the update gate until they install build 15+.

Check fails open (network/timeout → app continues) so a downed API cannot brick everyone. `GET /healthz` also reports `minIosBuildNumber` for ops.

---

## Smoke on a TestFlight device

1. App launches to Welcome (no Firebase crash).
2. Settings (after login) shows expected `API · release · https://…`.
3. Sign up → create contact → Home buckets render.
4. Push stays stubbed until Firebase + APNs are configured.
5. With `MIN_IOS_BUILD_NUMBER` above this install’s build, cold start shows the update gate only.
