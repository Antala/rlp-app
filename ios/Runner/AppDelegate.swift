import Flutter
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let networkQueue = DispatchQueue(label: "nz.co.antala.rlp_app.network")
  private let pathMonitor = NWPathMonitor()
  private var latestPath: NWPath?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    excludeAppDataFromBackup()
    pathMonitor.pathUpdateHandler = { [weak self] path in self?.latestPath = path }
    pathMonitor.start(queue: networkQueue)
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
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "isMetered" else { return result(FlutterMethodNotImplemented) }
      // Count the network as metered until the monitor has reported one.
      guard let self, let path = self.networkQueue.sync(execute: { self.latestPath }) else { return result(true) }
      result(path.status != .satisfied || path.isExpensive || path.isConstrained)
    }
  }
}
