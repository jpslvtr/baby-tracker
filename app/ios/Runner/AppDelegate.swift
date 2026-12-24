import FirebaseAuth
import Flutter
import UIKit
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HomeWidgets") {
      FlutterMethodChannel(name: "babytracker/widgets", binaryMessenger: registrar.messenger())
        .setMethodCallHandler(updateWidgets)
    }
  }
}

private func updateWidgets(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
  switch call.method {
  case "show":
    guard let snapshot = TimeSinceSnapshot(call.arguments) else {
      return result(FlutterError(code: "bad-arguments", message: nil, details: nil))
    }
    TimeSinceStore.snapshot = snapshot
    TimeSinceStore.refreshToken = Auth.auth().currentUser?.refreshToken
  case "clear":
    TimeSinceStore.snapshot = nil
    TimeSinceStore.refreshToken = nil
  default:
    return result(FlutterMethodNotImplemented)
  }
  WidgetCenter.shared.reloadAllTimelines()
  result(nil)
}

extension TimeSinceSnapshot {
  fileprivate init?(_ arguments: Any?) {
    guard let map = arguments as? [String: Any],
      let familyPath = map["familyPath"] as? String,
      let timeZone = map["timeZone"] as? String,
      let usesEmulator = map["usesEmulator"] as? Bool,
      let items = map["items"] as? [[String: Any]]
    else { return nil }
    self.init(
      familyPath: familyPath, timeZone: timeZone, usesEmulator: usesEmulator, tracked: [],
      times: [:])
    for item in items {
      guard let name = item["name"] as? String, let one = Tracked(rawValue: name) else {
        return nil
      }
      tracked.append(one)
      times[one] = TimeSince(
        since: (item["since"] as? NSNumber).map {
          Date(timeIntervalSince1970: $0.doubleValue / 1000)
        },
        isOngoing: item["isOngoing"] as? Bool ?? false)
    }
  }
}
