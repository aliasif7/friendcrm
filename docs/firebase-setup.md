# Firebase + FCM / APNs setup (Friend CRM)

Push is **optional for local API development**. Without credentials the due-notification worker still runs and writes `NotificationLog` rows with status `stubbed`; FCM send is skipped with a clear log line. `GET /healthz` reports `push.mode` as `firebase` or `stubbed` (no secrets).

## Founder checklist (exact clicks)

1. **Create Firebase project** — [Firebase Console](https://console.firebase.google.com/) → **Add project** → name it for Friend CRM (e.g. `friendcrm` / `Friend CRM`). Google Analytics optional.
2. **Add Android app** — Project overview → **Add app** → Android → package name **`com.friendcrm.friend_crm`** → Register → download **`google-services.json`** → place at `apps/mobile/android/app/google-services.json` (gitignored).
3. **Add iOS app** — **Add app** → iOS → bundle ID **`com.friendcrm.friendCrm`** → Register → download **`GoogleService-Info.plist`** → place at `apps/mobile/ios/Runner/GoogleService-Info.plist` (gitignored; add to Runner **Copy Bundle Resources** in Xcode).
4. **Attach APNs** — Project settings → **Cloud Messaging** → Apple app configuration for the Friend CRM iOS app → upload your existing Apple auth key (**.p8** + **Key ID** + **Team ID** from Apple Developer / App Store Connect). Reuse the same APNs key already used for other apps; do **not** create a second Apple key unless you want to.
5. **Generate service account** — Project settings → **Service accounts** → **Generate new private key** → save outside git as `services/api/secrets/firebase-service-account.json`.
6. **Set API env** — in `services/api/.env`, point at that file (or inline vars). See §2. Restart API → `GET /healthz` should show `"push":{"mode":"firebase"}`.
7. **Device smoke** — real configs on device → Settings → turn on **Gentle reminders** → due contact → worker sends real FCM (not `stubbed`).

App IDs must match the repo:

| Platform | ID |
|----------|-----|
| Android `applicationId` / namespace | `com.friendcrm.friend_crm` |
| iOS `PRODUCT_BUNDLE_IDENTIFIER` | `com.friendcrm.friendCrm` |

If you rename package/bundle IDs later, register Firebase apps for the **new** IDs and re-download client configs before shipping.

Without APNs on the Friend CRM iOS app, Android push can still work; iOS will not.

---

## 1. What gets created vs reused

| Asset | Action |
|-------|--------|
| Firebase **project** | **New** Friend CRM project (not DocAlert’s) |
| Android / iOS **apps** in that project | Register with Friend CRM package/bundle IDs above |
| Client configs (`google-services.json`, `GoogleService-Info.plist`) | Download **new** files for those apps; never commit |
| **Service account** JSON (API → FCM) | Generate **new** key in this project |
| APNs `.p8` (Apple Team / App Store Connect) | **Reuse** existing Key ID + Team ID; upload under this project’s iOS app |

---

## 2. API environment

Copy `services/api/.env.example` → `services/api/.env`. Any **one** of the following credential modes is enough. Env **names** match the DocAlert-style layout so ops muscle memory transfers; values must come from the **Friend CRM** Firebase project.

### Option A — path or JSON blob

```bash
FIREBASE_SERVICE_ACCOUNT_PATH=./secrets/firebase-service-account.json
# or:
# FIREBASE_SERVICE_ACCOUNT_JSON={"type":"service_account",...}
```

### Option B — path alias + project id

```bash
FIREBASE_PROJECT_ID=your-friendcrm-firebase-project-id
GOOGLE_APPLICATION_CREDENTIALS=./secrets/firebase-service-account.json
```

### Option C — inline (hosted / Railway — no file mount)

```bash
FIREBASE_PROJECT_ID=your-friendcrm-firebase-project-id
FIREBASE_CLIENT_EMAIL=firebase-adminsdk-...@....iam.gserviceaccount.com
FIREBASE_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"
```

### Resolution order

1. `FIREBASE_SERVICE_ACCOUNT_JSON`
2. `FIREBASE_SERVICE_ACCOUNT_PATH` (file must exist)
3. `GOOGLE_APPLICATION_CREDENTIALS` (file must exist)
4. `FIREBASE_PROJECT_ID` + `FIREBASE_CLIENT_EMAIL` + `FIREBASE_PRIVATE_KEY`

Checklist helper (no secrets printed):

```bash
./scripts/firebase-setup-checklist.sh
# or place a downloaded service-account JSON:
./scripts/firebase-setup-checklist.sh /absolute/path/to/friendcrm-firebase-service-account.json
```

Restart the API. First send / init should log `Firebase Admin initialized for FCM`.

---

## 3. Flutter client

```bash
cd apps/mobile
flutter pub get

# With Firebase config files present:
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000

# Without Firebase files the app still runs; Settings → Gentle reminders no-ops until configs exist.
```

### Android notes

- `POST_NOTIFICATIONS` is declared for Android 13+.
- The Google Services Gradle plugin is applied **only when** `android/app/google-services.json` exists, so builds still work without Firebase.
- Placeholder: `apps/mobile/android/app/google-services.json.example` (package `com.friendcrm.friend_crm`).

### iOS notes

- CocoaPods is required even when push is stubbed: `cd apps/mobile && flutter pub get && cd ios && pod install`, then open **`Runner.xcworkspace`**. See `apps/mobile/ios/Podfile` / `apps/mobile/ios/README.md`. Without pods, Archive fails with `Module 'firebase_core' not found`.
- Real **`GoogleService-Info.plist` is optional for UI / TestFlight Archive** — only needed for live FCM. Keep using the `.example` until Firebase Console configs exist.
- Push Notifications and Background Modes are enabled on the Runner target. Info.plist already lists `remote-notification`.
- Debug uses `aps-environment` = `development`; Release/Profile use `production`.
- Real `GoogleService-Info.plist` stays local and gitignored. The Xcode build phase **Copy GoogleService-Info.plist if present** copies it into the app bundle when the file exists at `apps/mobile/ios/Runner/GoogleService-Info.plist`. Builds without that file still succeed. Do not commit the plist.
- Physical device recommended for real APNs delivery.
- Placeholder: `apps/mobile/ios/Runner/GoogleService-Info.plist.example` (bundle `com.friendcrm.friendCrm`).

---

## 4. Manual smoke checklist

1. API `.env` has Friend CRM Firebase creds → `/healthz` shows `push.mode: firebase`.
2. Real `google-services.json` / `GoogleService-Info.plist` for Friend CRM IDs are in place.
3. Sign in → Settings → turn on **Gentle reminders** → `POST /v1/me/devices` succeeds with a real FCM token.
4. Create a contact with a cadence and no last-contacted (due immediately) → trigger worker (`POST /v1/admin/run-due-notifications` or wait for interval).
5. Notification arrives; tap opens contact detail (`contactId` in data payload).
6. Without creds, worker still writes `NotificationLog` with status `stubbed`.

---

## 5. Do not

- Commit `google-services.json`, `GoogleService-Info.plist`, service-account JSON, or `.env`.
- Paste private keys or full service-account JSON into chat / PRs.
- Point Friend CRM at another product’s client config files (wrong package/bundle).

---

## Footnote

Sharing one Firebase project across products is possible but **not** the default for Friend CRM. Prefer a dedicated project for isolation (quotas, billing, blast radius). Only the Apple APNs auth key (Team-scoped) is intentionally reused across apps.
