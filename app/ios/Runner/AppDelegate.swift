import CoreLocation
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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Places") {
      FlutterMethodChannel(name: "burplog/places", binaryMessenger: registrar.messenger())
        .setMethodCallHandler(findPlace)
    }
  }
}

private let geocoder = CLGeocoder()

/// Looks up the time zone of a typed place. This does not use the phone's
/// location, so it needs no permission.
private func findPlace(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
  guard call.method == "find" else { return result(FlutterMethodNotImplemented) }
  guard let typed = call.arguments as? String else {
    return result(FlutterError(code: "bad-arguments", message: nil, details: nil))
  }
  // It looks up one place at a time, and the latest is the one to answer.
  geocoder.cancelGeocode()
  geocoder.geocodeAddressString(typed) { places, error in
    if let error = error as? CLError,
      ![.geocodeFoundNoResult, .geocodeFoundPartialResult, .geocodeCanceled].contains(error.code)
    {
      return result(FlutterError(code: "lookup-failed", message: "\(error)", details: nil))
    }
    guard let place = places?.first, let zone = place.timeZone else { return result(nil) }
    var found = ["zone": zone.identifier]
    if place.administrativeArea == nil, place.locality == nil, place.postalCode == nil {
      found["wholeCountry"] = place.isoCountryCode
    }
    result(found)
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
