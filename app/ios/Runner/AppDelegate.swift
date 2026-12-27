import FirebaseAuth
import Flutter
import MapKit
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
        .setMethodCallHandler(PlaceSearch.shared.handle)
    }
  }
}

/// Finds places from the first letters of their names, and their time zones.
/// This does not use the phone's location, so it needs no permission.
private final class PlaceSearch: NSObject, MKLocalSearchCompleterDelegate {
  static let shared = PlaceSearch()

  private let completer = MKLocalSearchCompleter()
  private var waiting: FlutterResult?
  private var suggested: [[String: String]: MKLocalSearchCompletion] = [:]

  override init() {
    super.init()
    completer.delegate = self
    completer.resultTypes = .address
    if #available(iOS 18.0, *) {
      completer.addressFilter = MKAddressFilter(
        including: [.locality, .administrativeArea, .country, .postalCode])
    }
  }

  func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch (call.method, call.arguments) {
    case ("suggest", let typed as String):
      waiting?([])
      waiting = nil
      // It stays silent when asked the same thing twice.
      if typed == completer.queryFragment, !completer.isSearching {
        return result(suggestions())
      }
      waiting = result
      completer.queryFragment = typed
    case ("zone", let place as [String: String]):
      guard let completion = suggested[place] else { return result(nil) }
      findZone(of: completion, result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
    waiting?(suggestions())
    waiting = nil
  }

  func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
    waiting?(lookupFailed(error))
    waiting = nil
  }

  private func suggestions() -> [[String: String]] {
    completer.results.prefix(5).map { completion in
      let place = ["title": completion.title, "subtitle": completion.subtitle]
      suggested[place] = completion
      return place
    }
  }

  private func findZone(
    of completion: MKLocalSearchCompletion, _ result: @escaping FlutterResult
  ) {
    MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start {
      response, error in
      if let error { return result(self.lookupFailed(error)) }
      guard let item = response?.mapItems.first, let zone = item.timeZone else {
        return result(nil)
      }
      var found = ["zone": zone.identifier]
      let place = item.placemark
      if place.administrativeArea == nil, place.locality == nil, place.postalCode == nil {
        found["wholeCountry"] = place.isoCountryCode
      }
      result(found)
    }
  }

  private func lookupFailed(_ error: Error) -> FlutterError {
    FlutterError(code: "lookup-failed", message: "\(error)", details: nil)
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
