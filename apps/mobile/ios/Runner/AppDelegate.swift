import Flutter
import UIKit
import FirebaseMessaging

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Register plugins with the AppDelegate *before* returning from launch so
    // firebase_messaging can install its APNs callbacks and call
    // registerForRemoteNotifications during plugin init (not after UIScene
    // implicit-engine registration, which Flutter may apply at build time).
    GeneratedPluginRegistrant.register(with: self)

    // Explicit registration: guarantees APNs starts even if plugin init order
    // changes. Safe to call repeatedly; iOS delivers the device token async.
    application.registerForRemoteNotifications()

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    // Belt-and-suspenders: set FCM's APNs token directly so getAPNSToken()
    // cannot stay null if plugin lifecycle forwarding misses the callback.
    Messaging.messaging().apnsToken = deviceToken
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    NSLog("APNs registration failed: \(error.localizedDescription)")
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }
}
