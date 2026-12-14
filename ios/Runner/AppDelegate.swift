import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    excludeAppDataFromBackup()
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
  }
}
