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
    guard let json = call.arguments as? String,
      let snapshot = try? TimeSinceSnapshot(json: Data(json.utf8))
    else {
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
