import UIKit
import Flutter
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    
    // 1. Define custom action buttons
    let acceptAction = UNNotificationAction(
      identifier: "ACCEPT_ACTION",
      title: "Accept",
      options: [.foreground] // Opens the app when tapped
    )
    let declineAction = UNNotificationAction(
      identifier: "DECLINE_ACTION",
      title: "Decline",
      options: [.destructive] // Red text, runs in background
    )
    
    // 2. Register a category linking these actions
    let bookingCategory = UNNotificationCategory(
      identifier: "BOOKING_REQUEST",
      actions: [acceptAction, declineAction],
      intentIdentifiers: [],
      options: []
    )
    
    // 3. Register the category with the Notification Center
    UNUserNotificationCenter.current().setNotificationCategories([bookingCategory])
    
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
