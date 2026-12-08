# Friend CRM — iOS

## CocoaPods (required)

Flutter plugins (including **firebase_core** / **firebase_messaging**) are linked through CocoaPods. Without `pod install`, Xcode Archive fails with:

`Module 'firebase_core' not found` in `GeneratedPluginRegistrant.m`.

```bash
cd apps/mobile
flutter pub get
cd ios
pod install
open Runner.xcworkspace   # ← workspace, not .xcodeproj
```

| Setting | Value |
|---------|--------|
| Platform | iOS **15.0** (`Podfile`) |
| Frameworks | `use_frameworks! :linkage => :static` |
| Bundle ID | `com.friendcrm.friendCrm` |

`Pods/` is gitignored. Re-run `pod install` after changing Flutter plugins or pulling iOS changes.

## TestFlight UI without Firebase configs

- Do **not** need a real `GoogleService-Info.plist` to Archive or run the UI.
- Leave the example file as `GoogleService-Info.plist.example` only (gitignored real plist path).
- Dart `PushService` catches missing Firebase and continues; push stays stubbed.

## App icon / Organizer branding

- Asset catalog: `Runner/Assets.xcassets/AppIcon.appiconset` (includes **1024** marketing icon).
- Xcode setting: `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`.
- Product / display name: **Friend CRM** (not `Runner`). Build number comes from `pubspec.yaml` (`version: x.y.z+BUILD`).

### Verify before Archive (Ali)

1. `git pull` on `cursor/testflight-ui-build-44b2` (or merged `main`).
2. Open **`ios/Runner.xcworkspace`**.
3. Xcode → **Runner** → **Assets** → **AppIcon** — every slot (incl. App Store 1024) should show the mint two-people+heart icon, **not** Flutter blue / empty.
4. Runner target → **General** → **Display Name** = Friend CRM; **App Icons** source = **AppIcon**.
5. **Product → Clean Build Folder**, delete old archives in Organizer if needed.
6. **Product → Archive**. Organizer should list **Friend CRM** build **2** (or higher) with the mint icon — not a blue compass “Runner”.

Full Ali checklist: [`docs/testflight.md`](../../../docs/testflight.md).
