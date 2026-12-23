import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var filesChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Files dragged over the window or opened with the app.
    let channel = FlutterMethodChannel(
      name: "music_time/files",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { call, result in
      if call.method == "takePending" {
        let waiting = AppDelegate.waiting
        AppDelegate.waiting = []
        AppDelegate.channel = channel
        result(waiting)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    filesChannel = channel
    registerForDraggedTypes([.fileURL])

    super.awakeFromNib()
  }

  private func paths(_ sender: NSDraggingInfo) -> [String] {
    let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
    let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options)
    return (urls as? [URL] ?? []).map { $0.path }
  }

  private func send(_ event: String, _ paths: [String], _ sender: NSDraggingInfo?) {
    let point = sender?.draggingLocation ?? .zero
    let height = contentView?.bounds.height ?? frame.height
    filesChannel?.invokeMethod(event, arguments: [
      "paths": paths, "x": Double(point.x), "y": Double(height - point.y), "logical": true,
    ])
  }

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    let files = paths(sender)
    if files.isEmpty { return [] }
    send("dragEnter", files, sender)
    return .copy
  }

  func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    send("dragMove", [], sender)
    return .copy
  }

  func draggingExited(_ sender: NSDraggingInfo?) {
    send("dragLeave", [], sender)
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    let files = paths(sender)
    send(files.isEmpty ? "dragLeave" : "drop", files, sender)
    return !files.isEmpty
  }
}
