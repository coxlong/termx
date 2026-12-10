import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  private static let filesChannelName = "io.github.coxlong.termx/files"
  private static let keepAliveChannelName = "io.github.coxlong.termx/keepalive"
  private var filesChannel: FlutterMethodChannel?
  private var keepAliveChannel: FlutterMethodChannel?
  private var terminalChannel: FlutterMethodChannel?
  private var pendingPickResult: FlutterResult?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    cleanupUploadCache()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "TermxFilesBridge")?.messenger() {
      let channel = FlutterMethodChannel(
        name: Self.filesChannelName,
        binaryMessenger: messenger
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleFilesMethodCall(call, result: result)
      }
      filesChannel = channel

      let keepAlive = FlutterMethodChannel(
        name: Self.keepAliveChannelName,
        binaryMessenger: messenger
      )
      keepAlive.setMethodCallHandler { [weak self] call, result in
        self?.handleKeepAliveMethodCall(call, result: result)
      }
      keepAliveChannel = keepAlive

      let terminal = FlutterMethodChannel(
        name: "io.github.coxlong.termx/terminal",
        binaryMessenger: messenger
      )
      terminal.setMethodCallHandler { call, result in
        guard call.method == "openLink" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard let value = call.arguments as? String,
              let url = URL(string: value),
              let scheme = url.scheme, ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty else {
          result(false)
          return
        }
        DispatchQueue.main.async {
          UIApplication.shared.open(url, options: [:]) { result($0) }
        }
      }
      terminalChannel = terminal
    }
  }

  private func handleKeepAliveMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "setKeepScreenOn":
      let args = call.arguments as? [String: Any]
      let enabled = (args?["enabled"] as? Bool) ?? false
      DispatchQueue.main.async {
        UIApplication.shared.isIdleTimerDisabled = enabled
        result(nil)
      }
    case "updateKeepAlive":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleFilesMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "pickFile":
      if pendingPickResult != nil {
        result(FlutterError(code: "BUSY", message: "File picker already active", details: nil))
        return
      }
      guard let presenter = topViewController() else {
        result(FlutterError(code: "NO_PRESENTER", message: "No active view controller", details: nil))
        return
      }
      pendingPickResult = result
      let picker: UIDocumentPickerViewController
      if #available(iOS 14.0, *) {
        picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
      } else {
        picker = UIDocumentPickerViewController(documentTypes: ["public.item"], in: .import)
      }
      picker.delegate = self
      picker.allowsMultipleSelection = false
      presenter.present(picker, animated: true)

    case "saveToDownloads":
      guard
        let args = call.arguments as? [String: Any],
        let sourcePath = args["sourcePath"] as? String,
        let fileName = args["fileName"] as? String,
        !sourcePath.isEmpty,
        !fileName.isEmpty
      else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing path or fileName", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let location = try self.saveFileToDocuments(sourcePath: sourcePath, fileName: fileName)
          DispatchQueue.main.async { result(location) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "SAVE_FAILED", message: error.localizedDescription, details: nil))
          }
        }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let callback = pendingPickResult else { return }
    pendingPickResult = nil
    guard let url = urls.first else {
      callback(nil)
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let accessing = url.startAccessingSecurityScopedResource()
      defer {
        if accessing { url.stopAccessingSecurityScopedResource() }
      }
      do {
        let info = try self.copyUrlToTempCache(url)
        DispatchQueue.main.async { callback(info) }
      } catch {
        DispatchQueue.main.async {
          callback(FlutterError(code: "PICK_FAILED", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    guard let callback = pendingPickResult else { return }
    pendingPickResult = nil
    callback(nil)
  }

  private func copyUrlToTempCache(_ url: URL) throws -> [String: Any] {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("termx-uploads", isDirectory: true)
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let displayName = url.lastPathComponent.isEmpty ? "upload.bin" : url.lastPathComponent
    let safeName = displayName
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "\\", with: "_")
    let stamp = Int(Date().timeIntervalSince1970 * 1000)
    let dest = dir.appendingPathComponent("\(stamp)_\(safeName)")
    do {
      if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
      try fm.copyItem(at: url, to: dest)
    } catch {
      try? fm.removeItem(at: dest)
      throw error
    }
    let attrs = try fm.attributesOfItem(atPath: dest.path)
    let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
    return [
      "name": displayName,
      "path": dest.path,
      "size": size,
    ]
  }

  private func saveFileToDocuments(sourcePath: String, fileName: String) throws -> String {
    let fm = FileManager.default
    let docs = try fm.url(
      for: .documentDirectory,
      in: .userDomainMask,
      appropriateFor: nil,
      create: true
    )
    let termxDir = docs.appendingPathComponent("TermX", isDirectory: true)
    try fm.createDirectory(at: termxDir, withIntermediateDirectories: true)
    let safeName = fileName
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "\\", with: "_")
    var dest = termxDir.appendingPathComponent(safeName)
    if fm.fileExists(atPath: dest.path) {
      let base = (safeName as NSString).deletingPathExtension
      let ext = (safeName as NSString).pathExtension
      var idx = 1
      while fm.fileExists(atPath: dest.path) {
        let candidate = ext.isEmpty ? "\(base)-\(idx)" : "\(base)-\(idx).\(ext)"
        dest = termxDir.appendingPathComponent(candidate)
        idx += 1
      }
    }
    try fm.copyItem(at: URL(fileURLWithPath: sourcePath), to: dest)
    return "Files/TermX"
  }

  private func cleanupUploadCache() {
    DispatchQueue.global(qos: .utility).async {
      let fm = FileManager.default
      let dir = fm.temporaryDirectory.appendingPathComponent("termx-uploads", isDirectory: true)
      guard let files = try? fm.contentsOfDirectory(
        at: dir,
        includingPropertiesForKeys: [.contentModificationDateKey]
      ) else { return }
      let cutoff = Date().addingTimeInterval(-3600)
      for file in files {
        if let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
           modified < cutoff {
          try? fm.removeItem(at: file)
        }
      }
    }
  }

  private func topViewController() -> UIViewController? {
    let root = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first(where: { $0.isKeyWindow })?
      .rootViewController
    var current = root
    while let presented = current?.presentedViewController {
      current = presented
    }
    return current
  }
}
