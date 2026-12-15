# Ember — Flutter client

iOS + Android app for Ember (formerly Friend CRM). Bundle and package IDs are unchanged.

## Layout

```
lib/
  config/          # API base URL
  models/          # Contact, User, cadence preset constants (keep in sync with API)
  screens/
    auth/          # Welcome, signup, forgot/reset password
    home/          # Reach-out / Coming up / Warm connections
    contacts/      # Active list, archive, detail, create/edit
    settings/      # Timezone, push permission, sign out, delete account
  services/        # ApiClient, TokenStore, PushService (FCM)
  state/           # AuthState, ContactsState (Provider)
  theme/           # Midnight and Glow theme, warmth, warm copy
  widgets/         # Contact cards, glow avatars, Ember mark
```

Bottom tabs: **Home · People · Settings**. Archive is under People. Dark mode is the default; Settings can switch to light.

## Cadence / warmth / push (client contract)

- Cadence presets live in `lib/models/cadence.dart` and must match `services/api/src/lib/cadence.ts`.
- **Warmth** (`contact.warmth`) is relationship state from the API: `no_cadence | never | due | overdue | warm | archived`.
- **Home buckets** (`contact.homeBucket` / `GET /v1/home`) are list sections: `overdue | due | upcoming | ok` (plus `warm` array for ok + no-cadence). Gold avatar glow means reach-out is due — not that the connection is warm.
- New contacts with a cadence and no last-contacted date are **due immediately** until a reach-out is logged (or a last-contacted date is set on the form).
- Push: `PushService` no-ops until Firebase configs exist; Settings → **Gentle reminders** toggle requests permission and registers the FCM token via `POST /v1/me/devices` (off calls `DELETE /v1/me/devices`). Notification taps deep-link with `data.contactId`.

## Run

See the repo root [README](../../README.md). Typical:

```bash
flutter pub get
flutter run --dart-define-from-file=config/dev.json                      # iOS simulator
flutter run --dart-define-from-file=config/dev.android-emulator.json     # Android emulator
```

TestFlight / release: copy `config/release.json.example` → `config/release.json` with a **public HTTPS** `API_BASE_URL`, then see [`docs/testflight.md`](../../docs/testflight.md). Firebase **plist** configs are optional for UI builds, but iOS still needs CocoaPods:

```bash
cd ios && pod install && open Runner.xcworkspace
```

See [`ios/README.md`](ios/README.md). Missing pods → `Module 'firebase_core' not found`.

## Tests

```bash
flutter test
flutter analyze
```
