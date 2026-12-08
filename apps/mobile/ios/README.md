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

Full Ali checklist: [`docs/testflight.md`](../../../docs/testflight.md).
