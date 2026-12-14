import Flutter
import UIKit
import UserNotifications
#if canImport(WidgetKit)
import WidgetKit
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let widgetChannelName = "com.example.salat/home_widget"
  private let storageChannelName = "com.example.salat/storage"
  private let notificationsChannelName = "com.example.salat/notifications"

  private let appGroupSuite = "group.com.example.salat"
  private let payloadKey = "salat_widget_payload"
  private let ramadanKey = "salat_ramadan_mode"
  private let themeKey = "salat_widget_theme"
  private let opacityKey = "salat_widget_opacity"
  private let languageKey = "salat_widget_language"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()

    registerWidgetChannel(messenger: messenger)
    registerStorageChannel(messenger: messenger)
    registerNotificationsChannel(messenger: messenger)
  }

  private func registerWidgetChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: widgetChannelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(false)
        return
      }
      let defaults = UserDefaults(suiteName: self.appGroupSuite) ?? UserDefaults.standard

      switch call.method {
      case "updateWidgets":
        if let args = call.arguments as? [String: Any],
           let jsonData = try? JSONSerialization.data(withJSONObject: args, options: []),
           let jsonString = String(data: jsonData, encoding: .utf8) {
          defaults.set(jsonString, forKey: self.payloadKey)
          if let ramadan = args["ramadanMode"] as? Bool {
            defaults.set(ramadan, forKey: self.ramadanKey)
          }
          if let theme = args["widgetTheme"] as? String {
            defaults.set(theme, forKey: self.themeKey)
          }
          if let opacity = args["widgetOpacity"] as? Double {
            defaults.set(opacity, forKey: self.opacityKey)
          }
          if let language = args["widgetLanguage"] as? String {
            defaults.set(language, forKey: self.languageKey)
          }
          self.reloadTimelines()
          result(true)
        } else {
          result(false)
        }
      case "setRamadanMode":
        let args = call.arguments as? [String: Any]
        let enabled = args?["ramadanMode"] as? Bool ?? false
        defaults.set(enabled, forKey: self.ramadanKey)
        self.reloadTimelines()
        result(true)
      case "getRamadanMode":
        result(defaults.bool(forKey: self.ramadanKey))
      case "setCustomization":
        let args = call.arguments as? [String: Any]
        if let theme = args?["theme"] as? String {
          defaults.set(theme, forKey: self.themeKey)
        }
        if let opacity = args?["opacity"] as? Double {
          defaults.set(opacity, forKey: self.opacityKey)
        }
        if let language = args?["language"] as? String {
          defaults.set(language, forKey: self.languageKey)
        }
        self.reloadTimelines()
        result(true)
      case "requestPinWidget":
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func registerStorageChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: storageChannelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let defaults = UserDefaults.standard
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "readString":
        let key = args?["key"] as? String
        result(key.flatMap { defaults.string(forKey: $0) })
      case "writeString":
        if let key = args?["key"] as? String, let value = args?["value"] as? String {
          defaults.set(value, forKey: key)
          result(true)
        } else {
          result(false)
        }
      case "remove":
        if let key = args?["key"] as? String {
          defaults.removeObject(forKey: key)
          result(true)
        } else {
          result(false)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func registerNotificationsChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: notificationsChannelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let center = UNUserNotificationCenter.current()
      switch call.method {
      case "requestPermission":
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
          DispatchQueue.main.async {
            result(granted)
          }
        }
      case "scheduleAlarms":
        center.removeAllPendingNotificationRequests()
        let args = call.arguments as? [String: Any]
        let alarms = args?["alarms"] as? [[String: Any]] ?? []
        var count = 0
        let nowMs = Date().timeIntervalSince1970 * 1000.0
        for item in alarms {
          guard let id = item["id"] as? Int,
                let triggerMs = item["triggerAtMillis"] as? Double,
                triggerMs > nowMs else {
            continue
          }
          let content = UNMutableNotificationContent()
          content.title = item["title"] as? String ?? "Salat · Settat"
          content.body = item["body"] as? String ?? "Prayer time"
          let useAdhan = item["useAdhanAudio"] as? Bool ?? false
          content.sound = useAdhan ? .defaultCritical : .default

          let targetDate = Date(timeIntervalSince1970: triggerMs / 1000.0)
          let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: targetDate)
          let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
          let req = UNNotificationRequest(identifier: "salat_\(id)", content: content, trigger: trigger)
          center.add(req, withCompletionHandler: nil)
          count += 1
        }
        result(count)
      case "cancelAll":
        center.removeAllPendingNotificationRequests()
        result(true)
      case "testNotification":
        let content = UNMutableNotificationContent()
        content.title = "Salat · Settat"
        content.body = "Test prayer notification for Settat, Morocco."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let req = UNNotificationRequest(identifier: "salat_test", content: content, trigger: trigger)
        center.add(req) { error in
          DispatchQueue.main.async {
            result(error == nil)
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func reloadTimelines() {
    #if canImport(WidgetKit)
    if #available(iOS 14.0, *) {
      WidgetCenter.shared.reloadAllTimelines()
    }
    #endif
  }
}
