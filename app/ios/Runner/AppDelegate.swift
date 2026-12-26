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
      FlutterMethodChannel(name: "burplog/widgets", binaryMessenger: registrar.messenger())
        .setMethodCallHandler(updateWidgets)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Export") {
      FlutterMethodChannel(name: "burplog/export", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          shareFile(call, from: registrar.viewController, result)
        }
    }
  }
}

private func shareFile(
  _ call: FlutterMethodCall, from screen: UIViewController?, _ result: @escaping FlutterResult
) {
  guard call.method == "share" else { return result(FlutterMethodNotImplemented) }
  guard let file = call.arguments as? [String: String],
    let name = file["name"], let text = file["text"], let screen
  else {
    return result(FlutterError(code: "bad-arguments", message: nil, details: nil))
  }
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
  do {
    try Data(text.utf8).write(to: url, options: .completeFileProtection)
  } catch {
    return result(FlutterError(code: "write-failed", message: "\(error)", details: nil))
  }
  let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
  sheet.completionWithItemsHandler = { activity, completed, _, _ in
    // Backing out of one choice leaves the sheet open for another.
    guard completed || activity == nil else { return }
    try? FileManager.default.removeItem(at: url)
  }
  screen.present(sheet, animated: true) { result(nil) }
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
