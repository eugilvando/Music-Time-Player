import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // Files opened with the app before it was ready to play them.
  static var waiting: [String] = []
  static var channel: FlutterMethodChannel?

  override func application(_ application: NSApplication, open urls: [URL]) {
    let paths = urls.filter { $0.isFileURL }.map { $0.path }
    if paths.isEmpty { return }
    if let channel = AppDelegate.channel {
      channel.invokeMethod("open", arguments: ["paths": paths])
    } else {
      AppDelegate.waiting += paths
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
