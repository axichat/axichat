import Flutter
import UIKit
import UniformTypeIdentifiers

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ExportFilePlugin") {
      ExportFilePlugin.register(with: registrar)
    }
  }
}

final class ExportFilePlugin: NSObject, FlutterPlugin, UIDocumentPickerDelegate {
  private var registrar: FlutterPluginRegistrar?
  private var selection: FlutterResult?
  private var filename: String?
  private var channel: FlutterMethodChannel?
  private let io = DispatchQueue(label: "im.axi.axichat.exports")
  private struct Destination {
    let folder: URL
    var file: URL
    var created = false
    var completed = false
  }
  private var destinations: [String: Destination] = [:]

  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = ExportFilePlugin()
    plugin.registrar = registrar
    let channel = FlutterMethodChannel(name: "im.axi.axichat/exports", binaryMessenger: registrar.messenger())
    plugin.channel = channel
    registrar.addMethodCallDelegate(plugin, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    if call.method == "select" {
      guard selection == nil, let name = arguments?["filename"] as? String,
            !name.isEmpty, name == (name as NSString).lastPathComponent,
            let controller = registrar?.viewController else {
        result(FlutterError(code: "destination_unavailable", message: "Cannot select a destination", details: nil))
        return
      }
      selection = result
      filename = name
      let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
      picker.delegate = self
      picker.allowsMultipleSelection = false
      var presenter = controller
      while let presented = presenter.presentedViewController { presenter = presented }
      presenter.present(picker, animated: true)
      return
    }
    io.async {
      guard let handle = arguments?["handle"] as? String,
            var destination = self.destinations[handle] else {
        result(FlutterError(code: "destination_unavailable", message: "Destination access expired", details: nil))
        return
      }
      do {
        switch call.method {
        case "writeFile":
          guard let source = arguments?["sourcePath"] as? String else {
            throw CocoaError(.fileReadUnknown)
          }
          let requestedName = destination.file.lastPathComponent
          var copyNumber = 0
          while true {
            var coordinationError: NSError?
            var writeError: Error?
            var collision = false
            NSFileCoordinator().coordinate(writingItemAt: destination.file, options: [], error: &coordinationError) { url in
              do {
                let fd = Darwin.open(url.path, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR)
                guard fd >= 0 else {
                  let code = errno
                  if code == EEXIST {
                    collision = true
                    return
                  }
                  throw NSError(domain: NSPOSIXErrorDomain, code: Int(code))
                }
                destination.file = url
                destination.created = true
                let output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
                defer { try? output.close() }
                let input = try FileHandle(forReadingFrom: URL(fileURLWithPath: source))
                defer { try? input.close() }
                var completed: Int64 = 0
                while let bytes = try input.read(upToCount: 64 * 1024), !bytes.isEmpty {
                  try output.write(contentsOf: bytes)
                  completed += Int64(bytes.count)
                  let written = completed
                  DispatchQueue.main.async {
                    self.channel?.invokeMethod("progress", arguments: ["handle": handle, "completed": written])
                  }
                }
                try output.synchronize()
                try output.close()
                destination.completed = true
              } catch { writeError = error }
            }
            if let coordinationError { throw coordinationError }
            if let writeError { throw writeError }
            if !collision { break }
            copyNumber += 1
            destination.file = destination.folder.appendingPathComponent(
              Self.copyFilename(requestedName, number: copyNumber))
          }
        case "release":
          defer {
            destination.folder.stopAccessingSecurityScopedResource()
            self.destinations.removeValue(forKey: handle)
          }
          if destination.created && !destination.completed {
            try FileManager.default.removeItem(at: destination.file)
          }
          result(nil)
          return
        default:
          result(FlutterMethodNotImplemented)
          return
        }
        self.destinations[handle] = destination
        result(["filename": destination.file.lastPathComponent, "location": destination.file.path])
      } catch {
        if call.method != "release" { self.destinations[handle] = destination }
        result(FlutterError(code: "write_failed", message: "Unable to write the selected destination", details: nil))
      }
    }
  }

  private static func copyFilename(_ name: String, number: Int) -> String {
    let extensionName = (name as NSString).pathExtension
    let suffix = " (\(number))" + (extensionName.isEmpty ? "" : "." + extensionName)
    var stem = (name as NSString).deletingPathExtension
    while !stem.isEmpty && stem.utf8.count + suffix.utf8.count > Int(NAME_MAX) {
      stem.removeLast()
    }
    return stem + suffix
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = selection, let name = filename else { return }
    selection = nil
    filename = nil
    guard urls.count == 1, let folder = urls.first, folder.startAccessingSecurityScopedResource() else {
      result(FlutterError(code: "permission_denied", message: "Destination permission denied", details: nil))
      return
    }
    let file = folder.appendingPathComponent(name)
    let handle = UUID().uuidString
    io.async {
      self.destinations[handle] = Destination(folder: folder, file: file)
      result(["handle": handle, "filename": name, "location": file.path])
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    selection?(nil)
    selection = nil
    filename = nil
  }
}
