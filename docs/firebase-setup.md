# Firebase + FCM / APNs setup (Friend CRM)

Push is **optional for local API development**. Without credentials the due-notification worker still runs and writes `NotificationLog` rows with status `stubbed`; FCM send is skipped with a clear log line. `GET /healthz` reports `push.mode` as `firebase` or `stubbed` (no secrets).

## Reuse DocAlert’s Firebase project

Friend CRM should use the **same Firebase project** and **same server service account** already used by [DocAlert](https://github.com/aliasif7/DocAlert).

| Asset | Reuse? | Notes |
|-------|--------|-------|
| Firebase **project** | Yes | One project can host many Android/iOS apps |
| **Service account** JSON (API → FCM) | Yes | Project-scoped; same key sends to any app in the project |
| DocAlert `google-services.json` | **No** | Bound to `com.aliasif7.docalert` |
| DocAlert `GoogleService-Info.plist` | **No** | Bound to `com.aliasif7.docalert` |
| APNs `.p8` (Apple Team key) | Usually yes | Re-attach under the **new** Friend CRM iOS app in Firebase |

DocAlert package/bundle: `com.aliasif7.docalert`. Friend CRM IDs (must match Firebase app registrations):

| Platform | ID in this repo |
|----------|-----------------|
| Android `applicationId` / namespace | `com.friendcrm.friend_crm` |
| iOS `PRODUCT_BUNDLE_IDENTIFIER` | `com.friendcrm.friendCrm` |

If you rename package/bundle IDs later, register Firebase apps for the **new** IDs and re-download client configs before shipping.

---

## 1. What Ali must do in Firebase Console (manual)

1. Open [Firebase Console](https://console.firebase.google.com/) → the **existing DocAlert project** (do not create a second project unless you want isolation).
2. **Add app → Android**
   - Package name: `com.friendcrm.friend_crm` (must match `apps/mobile/android/app/build.gradle.kts`)
   - Download **`google-services.json`**
   - Place at `apps/mobile/android/app/google-services.json` (gitignored; see `.example` placeholder)
3. **Add app → iOS**
   - Bundle ID: `com.friendcrm.friendCrm` (must match Xcode `PRODUCT_BUNDLE_IDENTIFIER`)
   - Download **`GoogleService-Info.plist`**
   - Place at `apps/mobile/ios/Runner/GoogleService-Info.plist` (gitignored)
   - In Xcode, ensure the plist is in the Runner target **Copy Bundle Resources**
4. **Cloud Messaging**
   - Enable / confirm Cloud Messaging for the project
   - For **iOS**: Project settings → Cloud Messaging → Apple app configuration for the Friend CRM iOS app → upload APNs auth key (`.p8` + Key ID + Team ID). You can reuse the same Apple Team key used for DocAlert; it still must be attached to **this** iOS app entry.
5. **Service account** (server)
   - Prefer **reuse** the DocAlert service-account JSON already on disk / in Railway
   - Or: Project settings → Service accounts → Generate new private key → store outside git (e.g. `services/api/secrets/firebase-service-account.json`)

Without APNs credentials on the Friend CRM iOS app, Android push can still work; iOS will not.

---

## 2. API environment (DocAlert-compatible)

Copy `services/api/.env.example` → `services/api/.env`. Any **one** of the following credential modes is enough.

### Option A — Friend CRM path / JSON (native)

```bash
FIREBASE_SERVICE_ACCOUNT_PATH=./secrets/firebase-service-account.json
# or:
# FIREBASE_SERVICE_ACCOUNT_JSON={"type":"service_account",...}
```

### Option B — DocAlert drop-in (same var names)

Point at the same file DocAlert uses, or paste the same inline vars from DocAlert / Railway:

```bash
FIREBASE_PROJECT_ID=your-firebase-project-id
GOOGLE_APPLICATION_CREDENTIALS=./secrets/firebase-service-account.json
```

Or inline (no file mount — typical for Railway):

```bash
FIREBASE_PROJECT_ID=your-firebase-project-id
FIREBASE_CLIENT_EMAIL=firebase-adminsdk-...@....iam.gserviceaccount.com
FIREBASE_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"
```

### Resolution order

1. `FIREBASE_SERVICE_ACCOUNT_JSON`
2. `FIREBASE_SERVICE_ACCOUNT_PATH` (file must exist)
3. `GOOGLE_APPLICATION_CREDENTIALS` (file must exist)
4. `FIREBASE_PROJECT_ID` + `FIREBASE_CLIENT_EMAIL` + `FIREBASE_PRIVATE_KEY`

Quick local copy helper (prints checklist; never prints secret contents):

```bash
./scripts/link-docalert-firebase-env.sh /absolute/path/to/DocAlert/apps/api/secrets/firebase-service-account.json
```

Restart the API. First send / init should log `Firebase Admin initialized for FCM`. `GET /healthz` → `"push":{"mode":"firebase"}`.

---

## 3. Flutter client

```bash
cd apps/mobile
flutter pub get

# With Firebase config files present:
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000

# Without Firebase files the app still runs; Settings → Enable push no-ops until configs exist.
```

### Android notes

- `POST_NOTIFICATIONS` is declared for Android 13+.
- The Google Services Gradle plugin is applied **only when** `android/app/google-services.json` exists, so builds still work without Firebase.
- Placeholder: `apps/mobile/android/app/google-services.json.example` (package `com.friendcrm.friend_crm`).

### iOS notes

- Enable **Push Notifications** and **Background Modes → Remote notifications** on the Runner target (Info.plist already lists `remote-notification`).
- Add `aps-environment` entitlements (development / production) before device / TestFlight testing.
- `GoogleService-Info.plist` must be in **Copy Bundle Resources**.
- Physical device recommended for real APNs delivery.
- Placeholder: `apps/mobile/ios/Runner/GoogleService-Info.plist.example` (bundle `com.friendcrm.friendCrm`).

---

## 4. Manual smoke checklist

1. API `.env` has DocAlert-compatible or native Firebase creds → `/healthz` shows `push.mode: firebase`.
2. Real `google-services.json` / `GoogleService-Info.plist` for Friend CRM IDs (not DocAlert’s) are in place.
3. Sign in → Settings → **Enable** notifications → `POST /v1/me/devices` succeeds with a real FCM token.
4. Create a contact with a cadence and no last-contacted (due immediately) → trigger worker (`POST /v1/admin/run-due-notifications` or wait for interval).
5. Notification arrives; tap opens contact detail (`contactId` in data payload).
6. Without creds, worker still writes `NotificationLog` with status `stubbed`.

---

## 5. Do not

- Copy DocAlert client config files into Friend CRM (wrong package/bundle).
- Commit `google-services.json`, `GoogleService-Info.plist`, service-account JSON, or `.env`.
- Paste private keys or full service-account JSON into chat / PRs.
