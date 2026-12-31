import AVFoundation
import Cocoa
import FlutterMacOS
import Photos

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = NSRect(x: 0, y: 0, width: 520, height: 820)
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.center()
    self.minSize = NSSize(width: 440, height: 680)
    self.title = "Dev Splitter"

    RegisterGeneratedPlugins(registry: flutterViewController)
    if let registrar = Optional.some(
      flutterViewController.registrar(forPlugin: "MediaEnginePlugin")
    ) {
      MacMediaEnginePlugin.register(with: registrar)
    }

    super.awakeFromNib()
  }
}

final class MacMediaEnginePlugin: NSObject, FlutterPlugin {
  private let workerQueue = DispatchQueue(
    label: "com.devsplitter.app.mac_media_engine",
    qos: .userInitiated
  )

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.devsplitter.app/media_engine",
      binaryMessenger: registrar.messenger
    )
    let instance = MacMediaEnginePlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "getAppVersion" {
      let version =
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.1"
      result(version)
      return
    }

    if call.method == "openAppSettings" {
      DispatchQueue.main.async {
        if let url = URL(
          string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos"
        ) {
          result(NSWorkspace.shared.open(url))
        } else {
          result(false)
        }
      }
      return
    }

    guard let args = call.arguments as? [String: Any] else {
      result(
        FlutterError(code: "INVALID_ARGS", message: "Expected map arguments", details: nil)
      )
      return
    }

    switch call.method {
    case "getVideoInfo":
      guard let path = args["path"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing path", details: nil))
        return
      }
      workerQueue.async { self.getVideoInfo(path: path, result: result) }

    case "generateThumbnail":
      guard
        let path = args["path"] as? String,
        let outputPath = args["outputPath"] as? String
      else {
        result(
          FlutterError(
            code: "INVALID_ARGS",
            message: "Missing path or outputPath",
            details: nil
          )
        )
        return
      }
      let timeMs = (args["timeMs"] as? NSNumber)?.int64Value ?? 500
      workerQueue.async {
        self.generateThumbnail(
          path: path,
          timeMs: timeMs,
          outputPath: outputPath,
          result: result
        )
      }

    case "trimVideo":
      guard
        let path = args["path"] as? String,
        let outputPath = args["outputPath"] as? String,
        let startMs = (args["startMs"] as? NSNumber)?.int64Value,
        let endMs = (args["endMs"] as? NSNumber)?.int64Value
      else {
        result(
          FlutterError(code: "INVALID_ARGS", message: "Missing trim arguments", details: nil)
        )
        return
      }
      workerQueue.async {
        self.trimVideo(
          path: path,
          startMs: startMs,
          endMs: endMs,
          outputPath: outputPath,
          result: result
        )
      }

    case "splitVideo":
      guard
        let path = args["path"] as? String,
        let outputDir = args["outputDir"] as? String,
        let prefix = args["prefix"] as? String,
        let segmentSeconds = (args["segmentSeconds"] as? NSNumber)?.intValue,
        segmentSeconds > 0
      else {
        result(
          FlutterError(code: "INVALID_ARGS", message: "Missing split arguments", details: nil)
        )
        return
      }
      workerQueue.async {
        self.splitVideo(
          path: path,
          segmentSeconds: segmentSeconds,
          outputDir: outputDir,
          prefix: prefix,
          result: result
        )
      }

    case "saveToPhotos":
      guard let path = args["path"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing path", details: nil))
        return
      }
      self.saveToPhotosOrMovies(path: path, result: result)

    case "openExternalUrl":
      guard let urlString = args["url"] as? String, let url = URL(string: urlString) else {
        result(false)
        return
      }
      DispatchQueue.main.async {
        result(NSWorkspace.shared.open(url))
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func getVideoInfo(path: String, result: @escaping FlutterResult) {
    let url = URL(fileURLWithPath: path)
    let asset = AVURLAsset(url: url)
    let durationSec = CMTimeGetSeconds(asset.duration)
    let durationMs = durationSec.isFinite && durationSec > 0 ? Int64(durationSec * 1000.0) : 0

    var width = 0
    var height = 0
    if let videoTrack = asset.tracks(withMediaType: .video).first {
      let transformed = videoTrack.naturalSize.applying(videoTrack.preferredTransform)
      width = Int(abs(transformed.width).rounded())
      height = Int(abs(transformed.height).rounded())
    }

    let sizeBytes =
      (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?
        .int64Value ?? 0
    DispatchQueue.main.async {
      result([
        "durationMs": durationMs,
        "width": width,
        "height": height,
        "sizeBytes": sizeBytes,
      ])
    }
  }

  private func generateThumbnail(
    path: String,
    timeMs: Int64,
    outputPath: String,
    result: @escaping FlutterResult
  ) {
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: 720, height: 720)

    let durationSec = CMTimeGetSeconds(asset.duration)
    let targetSec = min(max(Double(timeMs) / 1000.0, 0.0), max(durationSec - 0.1, 0.0))
    let time = CMTime(seconds: targetSec, preferredTimescale: 600)

    do {
      let cgImage = try generator.copyCGImage(at: time, actualTime: nil)
      let bitmap = NSBitmapImageRep(cgImage: cgImage)
      guard
        let data = bitmap.representation(
          using: .jpeg,
          properties: [.compressionFactor: 0.85]
        )
      else {
        DispatchQueue.main.async {
          result(FlutterError(code: "THUMB_ERR", message: "Failed to encode JPEG", details: nil))
        }
        return
      }
      let outUrl = URL(fileURLWithPath: outputPath)
      try FileManager.default.createDirectory(
        at: outUrl.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      try data.write(to: outUrl, options: .atomic)
      DispatchQueue.main.async { result(outputPath) }
    } catch {
      DispatchQueue.main.async {
        result(
          FlutterError(code: "THUMB_ERR", message: error.localizedDescription, details: nil)
        )
      }
    }
  }

  private func trimVideo(
    path: String,
    startMs: Int64,
    endMs: Int64,
    outputPath: String,
    result: @escaping FlutterResult
  ) {
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    let outUrl = URL(fileURLWithPath: outputPath)
    do {
      try FileManager.default.createDirectory(
        at: outUrl.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
    } catch {
      DispatchQueue.main.async {
        result(FlutterError(code: "IO_ERR", message: error.localizedDescription, details: nil))
      }
      return
    }

    let start = CMTime(value: startMs, timescale: 1000)
    let duration = CMTime(value: max(endMs - startMs, 100), timescale: 1000)
    let range = CMTimeRange(start: start, duration: duration)

    do {
      try exportRangeSync(asset: asset, timeRange: range, outputUrl: outUrl)
      let info = assetStats(url: outUrl)
      DispatchQueue.main.async {
        result([
          "path": outputPath,
          "durationMs": info.durationMs,
          "sizeBytes": info.sizeBytes,
        ])
      }
    } catch {
      DispatchQueue.main.async {
        result(
          FlutterError(code: "TRIM_ERR", message: error.localizedDescription, details: nil)
        )
      }
    }
  }

  private func splitVideo(
    path: String,
    segmentSeconds: Int,
    outputDir: String,
    prefix: String,
    result: @escaping FlutterResult
  ) {
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    let totalMs = Int64((CMTimeGetSeconds(asset.duration) * 1000.0).rounded())
    if totalMs <= 0 {
      DispatchQueue.main.async {
        result(
          FlutterError(
            code: "INVALID_VIDEO",
            message: "Video duration is zero",
            details: nil
          )
        )
      }
      return
    }

    let dirUrl = URL(fileURLWithPath: outputDir, isDirectory: true)
    do {
      try FileManager.default.createDirectory(at: dirUrl, withIntermediateDirectories: true)
    } catch {
      DispatchQueue.main.async {
        result(FlutterError(code: "IO_ERR", message: error.localizedDescription, details: nil))
      }
      return
    }

    let stepMs = Int64(segmentSeconds) * 1000
    var segments: [[String: Any]] = []
    var startMs: Int64 = 0
    var index = 1

    while startMs < totalMs {
      let endMs = min(startMs + stepMs, totalMs)
      if endMs - startMs < 250 {
        break
      }
      let filename = String(format: "%@_part%02d.mp4", prefix, index)
      let outUrl = dirUrl.appendingPathComponent(filename)
      let range = CMTimeRange(
        start: CMTime(value: startMs, timescale: 1000),
        duration: CMTime(value: endMs - startMs, timescale: 1000)
      )

      do {
        try exportRangeSync(asset: asset, timeRange: range, outputUrl: outUrl)
        let info = assetStats(url: outUrl)
        segments.append([
          "path": outUrl.path,
          "index": index,
          "startMs": startMs,
          "endMs": endMs,
          "durationMs": info.durationMs > 0 ? info.durationMs : (endMs - startMs),
          "sizeBytes": info.sizeBytes,
        ])
      } catch {
        DispatchQueue.main.async {
          result(
            FlutterError(code: "SPLIT_ERR", message: error.localizedDescription, details: nil)
          )
        }
        return
      }

      startMs = endMs
      index += 1
    }

    DispatchQueue.main.async { result(segments) }
  }

  private func exportRangeSync(asset: AVAsset, timeRange: CMTimeRange, outputUrl: URL) throws {
    let presets = [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality]
    var lastError: Error?

    for preset in presets {
      if FileManager.default.fileExists(atPath: outputUrl.path) {
        try? FileManager.default.removeItem(at: outputUrl)
      }
      guard let exporter = AVAssetExportSession(asset: asset, presetName: preset) else {
        continue
      }
      exporter.outputURL = outputUrl
      exporter.outputFileType = .mp4
      exporter.timeRange = timeRange
      exporter.shouldOptimizeForNetworkUse = true

      let semaphore = DispatchSemaphore(value: 0)
      exporter.exportAsynchronously { semaphore.signal() }
      semaphore.wait()

      if exporter.status == .completed {
        return
      }
      lastError = exporter.error
    }

    throw lastError ?? NSError(
      domain: "DevSplitterMediaEngine",
      code: -1,
      userInfo: [NSLocalizedDescriptionKey: "Export failed for all presets"]
    )
  }

  private func assetStats(url: URL) -> (durationMs: Int64, sizeBytes: Int64) {
    let asset = AVURLAsset(url: url)
    let sec = CMTimeGetSeconds(asset.duration)
    let durationMs = sec.isFinite && sec > 0 ? Int64((sec * 1000.0).rounded()) : 0
    let sizeBytes =
      (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?
        .int64Value ?? 0
    return (durationMs, sizeBytes)
  }

  private func saveToPhotosOrMovies(path: String, result: @escaping FlutterResult) {
    guard FileManager.default.fileExists(atPath: path) else {
      DispatchQueue.main.async {
        result([
          "success": false,
          "status": "missing_file",
          "message": "Video file was not found on disk.",
        ])
      }
      return
    }

    let rwStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    if rwStatus == .authorized || rwStatus == .limited {
      performPhotoSave(path: path, toAlbum: rwStatus == .authorized, result: result)
      return
    }

    let addStatus = PHPhotoLibrary.authorizationStatus(for: .addOnly)
    if addStatus == .authorized {
      performPhotoSave(path: path, toAlbum: false, result: result)
      return
    }

    if addStatus == .notDetermined {
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { newStatus in
        if newStatus == .authorized {
          self.performPhotoSave(path: path, toAlbum: false, result: result)
        } else {
          self.saveToMoviesFolder(path: path, result: result)
        }
      }
      return
    }

    saveToMoviesFolder(path: path, result: result)
  }

  private func performPhotoSave(path: String, toAlbum: Bool, result: @escaping FlutterResult) {
    let url = URL(fileURLWithPath: path)
    if toAlbum {
      saveToAlbum(url: url, albumName: "Dev Splitter") { ok, _ in
        if ok {
          DispatchQueue.main.async {
            result(["success": true, "status": "ok", "message": "Saved to Photos (Dev Splitter)"])
          }
        } else {
          self.saveToMoviesFolder(path: path, result: result)
        }
      }
      return
    }

    PHPhotoLibrary.shared().performChanges({
      PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
    }) { ok, _ in
      if ok {
        DispatchQueue.main.async {
          result(["success": true, "status": "ok", "message": "Saved to Photos"])
        }
      } else {
        self.saveToMoviesFolder(path: path, result: result)
      }
    }
  }

  private func saveToAlbum(
    url: URL,
    albumName: String,
    completion: @escaping (Bool, Error?) -> Void
  ) {
    let fetchOptions = PHFetchOptions()
    fetchOptions.predicate = NSPredicate(format: "title = %@", albumName)
    if let existing = PHAssetCollection.fetchAssetCollections(
      with: .album,
      subtype: .any,
      options: fetchOptions
    ).firstObject {
      PHPhotoLibrary.shared().performChanges({
        if let assetReq = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url),
           let placeholder = assetReq.placeholderForCreatedAsset,
           let albumReq = PHAssetCollectionChangeRequest(for: existing) {
          albumReq.addAssets([placeholder] as NSArray)
        }
      }, completionHandler: completion)
      return
    }

    PHPhotoLibrary.shared().performChanges({
      PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: albumName)
    }) { created, _ in
      if created {
        self.saveToAlbum(url: url, albumName: albumName, completion: completion)
      } else {
        PHPhotoLibrary.shared().performChanges({
          PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }, completionHandler: completion)
      }
    }
  }

  private func saveToMoviesFolder(path: String, result: @escaping FlutterResult) {
    do {
      let moviesRoot = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies")
      let targetDir = moviesRoot.appendingPathComponent("Dev Splitter", isDirectory: true)
      try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)

      let srcUrl = URL(fileURLWithPath: path)
      var dstUrl = targetDir.appendingPathComponent(srcUrl.lastPathComponent)
      if FileManager.default.fileExists(atPath: dstUrl.path) {
        let stem = srcUrl.deletingPathExtension().lastPathComponent
        let ext = srcUrl.pathExtension
        dstUrl = targetDir.appendingPathComponent(
          "\(stem)_\(Int(Date().timeIntervalSince1970)).\(ext)"
        )
      }
      try FileManager.default.copyItem(at: srcUrl, to: dstUrl)
      DispatchQueue.main.async {
        result([
          "success": true,
          "status": "ok",
          "message": "Saved to Movies/Dev Splitter",
        ])
      }
    } catch {
      DispatchQueue.main.async {
        result([
          "success": false,
          "status": "save_error",
          "message": "Failed to save video: \(error.localizedDescription)",
        ])
      }
    }
  }
}
