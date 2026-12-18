import Flutter
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let pathMonitor = NWPathMonitor()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    excludeAppDataFromBackup()
    pathMonitor.start(queue: DispatchQueue(label: "nz.co.antala.rlp_app.network"))
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Keeps recordings off iCloud backup, and the re-downloadable speech model with them.
  private func excludeAppDataFromBackup() {
    let fileManager = FileManager.default
    let folders = [
      fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("collections"),
      fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0],
    ]
    for folder in folders {
      var url = folder
      try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try? url.setResourceValues(values)
    }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    answerNetworkCost(on: engineBridge.pluginRegistry)
  }

  /// Answers whether the network is expensive, such as mobile data or a hotspot, or constrained by Low Data Mode.
  private func answerNetworkCost(on registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "NetworkCost") else { return }
    let channel = FlutterMethodChannel(name: "nz.co.antala.rlp_app/network", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [pathMonitor] call, result in
      guard call.method == "isMetered" else { return result(FlutterMethodNotImplemented) }
      let path = pathMonitor.currentPath
      result(path.isExpensive || path.isConstrained)
    }
  }
}
