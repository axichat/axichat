import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    ExportFilePlugin.register(with: flutterViewController.registrar(forPlugin: "ExportFilePlugin"))

    super.awakeFromNib()
  }
}

final class ExportFilePlugin: NSObject, FlutterPlugin {
  private let channel: FlutterMethodChannel

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "im.axi.axichat/exports", binaryMessenger: registrar.messenger)
    registrar.addMethodCallDelegate(ExportFilePlugin(channel: channel), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "writeFile" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let arguments = call.arguments as? [String: String],
          let handle = arguments["handle"], !handle.isEmpty,
          let sourcePath = arguments["sourcePath"], (sourcePath as NSString).isAbsolutePath,
          let destinationPath = arguments["destinationPath"], (destinationPath as NSString).isAbsolutePath else {
      result(FlutterError(code: "destination_unavailable", message: "Invalid save destination", details: nil))
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let saved = try Self.writeFile(
          source: URL(fileURLWithPath: sourcePath),
          destination: URL(fileURLWithPath: destinationPath)
        ) { completed in
          DispatchQueue.main.async {
            self.channel.invokeMethod("progress", arguments: ["handle": handle, "completed": completed])
          }
        }
        DispatchQueue.main.async {
          result(["filename": saved.lastPathComponent, "location": saved.path])
        }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "write_failed", message: "Unable to write the selected destination", details: nil))
        }
      }
    }
  }

  static func writeFile(source: URL, destination: URL, onProgress: (Int64) -> Void) throws -> URL {
    var coordinationError: NSError?
    var writeError: Error?
    var saved: URL?
    NSFileCoordinator().coordinate(writingItemAt: destination, options: .forReplacing, error: &coordinationError) { url in
      do {
        let files = FileManager.default
        var isDirectory: ObjCBool = false
        let exists = files.fileExists(atPath: url.path, isDirectory: &isDirectory)
        guard !isDirectory.boolValue else { throw CocoaError(.fileWriteInvalidFileName) }
        let directory = try files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                      appropriateFor: url, create: true)
        defer { _ = Darwin.rmdir(directory.path) }
        let staging = directory.appendingPathComponent("export.part")
        let fd = Darwin.open(staging.path, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? output.close() }
        var created = stat()
        guard fstat(fd, &created) == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer {
          var remaining = stat()
          if lstat(staging.path, &remaining) == 0,
             remaining.st_dev == created.st_dev, remaining.st_ino == created.st_ino {
            _ = Darwin.unlink(staging.path)
          }
        }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        var completed: Int64 = 0
        while true {
          let bytesWritten = try autoreleasepool { () throws -> Int in
            guard let bytes = try input.read(upToCount: 64 * 1024), !bytes.isEmpty else { return 0 }
            try output.write(contentsOf: bytes)
            return bytes.count
          }
          guard bytesWritten > 0 else { break }
          completed += Int64(bytesWritten)
          onProgress(completed)
        }
        try output.synchronize()
        try output.close()
        if exists {
          let replacement = try files.replaceItemAt(url, withItemAt: staging)
          if let replacement { saved = replacement } else { saved = url }
        } else {
          try files.moveItem(at: staging, to: url)
          saved = url
        }
      } catch { writeError = error }
    }
    if let coordinationError { throw coordinationError }
    if let writeError { throw writeError }
    guard let saved else { throw CocoaError(.fileWriteUnknown) }
    return saved
  }
}
