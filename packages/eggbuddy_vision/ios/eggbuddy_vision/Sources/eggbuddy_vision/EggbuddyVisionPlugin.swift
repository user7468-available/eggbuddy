import CoreVideo
import Flutter
import MediaPipeTasksVision
import UIKit

/// Runs MediaPipe Pose (33), Hand (21 x 2) and Face (478 + blendshapes)
/// landmarkers on camera frames (BGRA) or JPEGs (ESP32-CAM).
///
/// The iOS camera plugin already delivers upright (and, for the front camera,
/// mirrored) frames, so they are passed to MediaPipe as `.up`. All work runs on
/// one serial queue; landmarks come back normalised to the upright image.
public class EggbuddyVisionPlugin: NSObject, FlutterPlugin {
  private let registrar: FlutterPluginRegistrar
  private let queue = DispatchQueue(label: "com.eggbuddy.vision", qos: .userInitiated)

  private var pose: PoseLandmarker?
  private var hands: HandLandmarker?
  private var face: FaceLandmarker?
  private var lastTimestamp = -1

  init(registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "eggbuddy/vision", binaryMessenger: registrar.messenger())
    let instance = EggbuddyVisionPlugin(registrar: registrar)
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "init":
      run(result) {
        try self.load(args)
        return nil
      }
    case "detect":
      run(result) { try self.detect(args) }
    case "close":
      run(result) {
        self.pose = nil
        self.hands = nil
        self.face = nil
        return nil
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func run(_ result: @escaping FlutterResult, _ block: @escaping () throws -> Any?) {
    queue.async {
      do {
        let value = try block()
        DispatchQueue.main.async { result(value) }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "vision_failed", message: "\(error)", details: nil))
        }
      }
    }
  }

  private enum VisionError: Error {
    case missingModel(String)
    case badImage(String)
  }

  private func modelPath(_ asset: String) throws -> String {
    let key = registrar.lookupKey(forAsset: asset)
    guard let path = Bundle.main.path(forResource: key, ofType: nil) else {
      throw VisionError.missingModel(asset)
    }
    return path
  }

  private func load(_ args: [String: Any]) throws {
    if pose == nil {
      let o = PoseLandmarkerOptions()
      o.baseOptions.modelAssetPath = try modelPath(args["pose"] as? String ?? "")
      o.runningMode = .video
      o.numPoses = 1
      pose = try PoseLandmarker(options: o)
    }
    if hands == nil {
      let o = HandLandmarkerOptions()
      o.baseOptions.modelAssetPath = try modelPath(args["hands"] as? String ?? "")
      o.runningMode = .video
      o.numHands = 2
      hands = try HandLandmarker(options: o)
    }
    if face == nil {
      let o = FaceLandmarkerOptions()
      o.baseOptions.modelAssetPath = try modelPath(args["face"] as? String ?? "")
      o.runningMode = .video
      o.numFaces = 1
      o.outputFaceBlendshapes = true
      face = try FaceLandmarker(options: o)
    }
  }

  private static func orientation(_ degrees: Int) -> UIImage.Orientation {
    switch ((degrees % 360) + 360) % 360 {
    case 90: return .right
    case 180: return .down
    case 270: return .left
    default: return .up
    }
  }

  /// Copies BGRA camera bytes into a new pixel buffer MediaPipe can read.
  private func pixelBuffer(_ data: Data, width: Int, height: Int, bytesPerRow: Int) throws
    -> CVPixelBuffer
  {
    guard width > 0, height > 0, bytesPerRow >= width * 4, data.count >= bytesPerRow * height
    else {
      throw VisionError.badImage("bgra \(width)x\(height) row \(bytesPerRow) bytes \(data.count)")
    }
    var pb: CVPixelBuffer?
    let attrs: [String: Any] = [kCVPixelBufferIOSurfacePropertiesKey as String: [:]]
    let status = CVPixelBufferCreate(
      kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, attrs as CFDictionary, &pb)
    guard status == kCVReturnSuccess, let buffer = pb else {
      throw VisionError.badImage("CVPixelBufferCreate \(status)")
    }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    guard let dst = CVPixelBufferGetBaseAddress(buffer) else {
      throw VisionError.badImage("no base address")
    }
    let dstRow = CVPixelBufferGetBytesPerRow(buffer)
    let rowBytes = min(width * 4, dstRow)
    data.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
      guard let base = src.baseAddress else { return }
      for y in 0..<height {
        memcpy(dst + y * dstRow, base + y * bytesPerRow, rowBytes)
      }
    }
    return buffer
  }

  private func image(_ args: [String: Any]) throws -> MPImage {
    guard let typed = args["bytes"] as? FlutterStandardTypedData else {
      throw VisionError.badImage("bytes missing")
    }
    let rotation = Self.orientation(args["rotation"] as? Int ?? 0)
    switch args["format"] as? String {
    case "bgra":
      let pb = try pixelBuffer(
        typed.data,
        width: args["width"] as? Int ?? 0,
        height: args["height"] as? Int ?? 0,
        bytesPerRow: args["bytesPerRow"] as? Int ?? 0)
      return try MPImage(pixelBuffer: pb, orientation: rotation)
    case "jpeg":
      guard let ui = UIImage(data: typed.data) else {
        throw VisionError.badImage("jpeg decode failed")
      }
      return try MPImage(uiImage: ui)
    default:
      throw VisionError.badImage("unsupported format")
    }
  }

  private static func floats(_ values: [Float]) -> FlutterStandardTypedData {
    let data = values.withUnsafeBufferPointer { Data(buffer: $0) }
    return FlutterStandardTypedData(float32: data)
  }

  private static func points(_ lms: [NormalizedLandmark], withVisibility: Bool) -> [Float] {
    var out: [Float] = []
    out.reserveCapacity(lms.count * (withVisibility ? 4 : 3))
    for lm in lms {
      out.append(lm.x)
      out.append(lm.y)
      out.append(lm.z)
      if withVisibility { out.append(lm.visibility?.floatValue ?? 0) }
    }
    return out
  }

  private func detect(_ args: [String: Any]) throws -> [String: Any] {
    let img = try image(args)
    // VIDEO mode needs strictly increasing timestamps.
    let requested = args["timestampMs"] as? Int ?? 0
    let ts = requested <= lastTimestamp ? lastTimestamp + 1 : requested
    lastTimestamp = ts

    var out: [String: Any] = [:]

    if (args["pose"] as? Bool) != false, let p = pose {
      let r = try p.detect(videoFrame: img, timestampInMilliseconds: ts)
      if let lms = r.landmarks.first {
        out["pose"] = Self.floats(Self.points(lms, withVisibility: true))
      }
    }

    if (args["hands"] as? Bool) != false, let h = hands {
      let r = try h.detect(videoFrame: img, timestampInMilliseconds: ts)
      var list: [[String: Any]] = []
      for (i, lms) in r.landmarks.enumerated() {
        let cat = i < r.handedness.count ? r.handedness[i].first : nil
        list.append([
          "label": cat?.categoryName ?? "",
          "score": Double(cat?.score ?? 0),
          "points": Self.floats(Self.points(lms, withVisibility: false)),
        ])
      }
      out["hands"] = list
      out["handsRan"] = true
    }

    if (args["face"] as? Bool) != false, let f = face {
      let r = try f.detect(videoFrame: img, timestampInMilliseconds: ts)
      if let lms = r.faceLandmarks.first {
        var blend: [String: Double] = [:]
        for c in r.faceBlendshapes.first?.categories ?? [] {
          if let name = c.categoryName { blend[name] = Double(c.score) }
        }
        out["face"] = [
          "points": Self.floats(Self.points(lms, withVisibility: false)),
          "blendshapes": blend,
        ]
      }
      out["faceRan"] = true
    }
    return out
  }
}
