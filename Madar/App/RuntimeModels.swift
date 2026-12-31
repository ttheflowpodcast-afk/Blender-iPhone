import Foundation

#if canImport(CoreML)
  import CoreML
  import CoreGraphics
  import ImageIO
  import Darwin
  import os
#endif
#if canImport(WhisperKit)
  import WhisperKit
#endif

// Only the manifest from the signed bundle may prescribe filenames. Never load a supplied manifest.
struct RuntimeModel: Identifiable, Decodable, Sendable {
  struct File: Decodable, Sendable {
    let name, sha256: String
    let size: Int
  }
  let id, title, source, revision, license, runtime: String
  let files: [File]
  var bytes: Int { files.reduce(0) { $0 + $1.size } }
  var supported: Bool {
    switch id {
    #if MADAR_QWEN
      case "qwen": return true
    #endif
    #if canImport(WhisperKit)
      case "whisper": return true
    #endif
    #if canImport(CoreML)
      case "x2": return true
    #endif
    default: return false
    }
  }
  static var all: [Self] {
    guard let url = Bundle.main.url(forResource: "RuntimeModels", withExtension: "json"),
      let b = try? Data(contentsOf: url)
    else { return [] }
    return (try? JSONDecoder().decode([Self].self, from: b)) ?? []
  }
  var root: URL {
    ModelStorage.shared.file(id + "-" + revision + "-" + String(files.last!.sha256.prefix(12)))
  }
  var ready: Bool {
    FileManager.default.fileExists(atPath: root.appendingPathComponent(".verified").path)
  }
  func checked(_ origin: URL, copyingTo destination: URL? = nil) throws {
    let fm = FileManager.default
    for part in files {
      try Task.checkCancellation()
      let components = part.name.split(separator: "/").map(String.init)
      guard !components.isEmpty, !components.contains(".."), !part.name.hasPrefix("/") else {
        throw Failure(error: "invalid")
      }
      var file = origin
      for path in [""] + components {
        if !path.isEmpty { file.appendPathComponent(path) }
        guard try file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
          throw Failure(error: "model")
        }
      }
      try PinnedModel.check(file, size: part.size, sha: part.sha256)
      if let destination {
        let to = destination.appendingPathComponent(part.name)
        try fm.createDirectory(
          at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: file, to: to)
        try PinnedModel.check(to, size: part.size, sha: part.sha256)
      }
    }
  }
}
#if canImport(CoreML)
  extension RuntimeModel {
    func install(_ selected: URL) async throws {
      let fm = FileManager.default
      let tmp = ModelStorage.shared.file(".stage-" + UUID().uuidString)
      defer { try? fm.removeItem(at: tmp) }
      let capacity =
        try ModelStorage.shared.root.resourceValues(forKeys: [
          .volumeAvailableCapacityForImportantUsageKey
        ]).volumeAvailableCapacityForImportantUsage ?? 0
      guard supported, !ready, capacity > Int64(bytes) + (180 << 20) else {
        throw Failure(error: "storage")
      }
      let access = selected.startAccessingSecurityScopedResource()
      defer { if access { selected.stopAccessingSecurityScopedResource() } }
      let dest = id == "x2" ? tmp.appendingPathComponent("MadarX2.mlpackage") : tmp
      var fault: Error?
      var coordinatorError: NSError?
      NSFileCoordinator().coordinate(
        readingItemAt: selected, options: .withoutChanges, error: &coordinatorError
      ) { url in
        do {
          if id == "qwen" {
            let part = files[0]
            try PinnedModel.check(url, size: part.size, sha: part.sha256)
            try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            try fm.copyItem(at: url, to: tmp.appendingPathComponent(part.name))
            try checked(tmp)
          } else {
            try checked(url, copyingTo: dest)
          }
        } catch { fault = error }
      }
      if let fault { throw fault }
      if let coordinatorError { throw coordinatorError }
      try Task.checkCancellation()
      if id == "x2" {
        let compiled = try await MLModel.compileModel(at: dest)
        defer { try? fm.removeItem(at: compiled) }
        let model = try MLModel(
          contentsOf: compiled, configuration: ComputeChoice.cpu.configuration)
        let tile = try MLMultiArray(shape: [1, 3, 128, 128], dataType: .float16)
        for i in 0..<tile.count { tile[i] = 0 }
        _ = try Self.output(model, tile)
        try fm.moveItem(at: compiled, to: tmp.appendingPathComponent("Model.mlmodelc"))
      }
      try Task.checkCancellation()
      try Data().write(to: tmp.appendingPathComponent(".verified"))
      try fm.moveItem(at: tmp, to: root)
    }
    static func checkBudget(_ bytes: Int) throws {
      try Task.checkCancellation()
      guard
        ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue,
        os_proc_available_memory() > bytes
      else { throw Failure(error: "pressure") }
    }
    func classify(_ text: String) async throws -> [MadarToolRegistry.Step] {
      #if MADAR_QWEN
        guard id == "qwen", ready, !text.contains("\0") else { throw Failure(error: "model") }
        _ = try MadarToolRegistry.plan(text)
        try Self.checkBudget(1400 << 20)
        try checked(root)
        let action = madar_qwen(root.appendingPathComponent(files[0].name).path, text)
        try Task.checkCancellation()
        return try MadarToolRegistry.validated(text, proposal: action)
      #else
        throw Failure(error: "unsupported")
      #endif
    }
    func transcribe(_ file: URL, arabic: Bool) async throws -> String {
      #if canImport(WhisperKit)
        guard id == "whisper", ready else { throw Failure(error: "model") }
        try Self.checkBudget(640 << 20)
        try checked(root)
        let engine = try await WhisperKit(
          modelFolder: root.path, tokenizerFolder: root, verbose: false, prewarm: false, load: true,
          download: false)
        let options = DecodingOptions(
          language: arabic ? "ar" : nil, temperatureFallbackCount: 0, sampleLength: 100,
          detectLanguage: !arabic, skipSpecialTokens: true, withoutTimestamps: true)
        let results = try await engine.transcribe(audioPath: file.path, decodeOptions: options)
        try Task.checkCancellation()
        let text = results.flatMap { $0.segments }.filter { $0.noSpeechProb < 0.55 }.map { $0.text }
          .joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= 600 else { throw Failure(error: "invalid") }
        return text
      #else
        throw Failure(error: "unsupported")
      #endif
    }
    private static func output(_ model: MLModel, _ input: MLMultiArray) throws -> MLMultiArray {
      let features = try MLDictionaryFeatureProvider(dictionary: [
        "rgb": MLFeatureValue(multiArray: input)
      ])
      guard
        let v = try model.prediction(from: features).featureValue(for: "upscaled")?.multiArrayValue,
        v.dataType == .float32, v.shape.map(\.intValue) == [1, 3, 256, 256],
        v.strides.suffix(3).map(\.intValue) == [65536, 256, 1]
      else { throw Failure(error: "shape") }
      return v
    }
    // 128px input, 16px context, 16px crossfade. Display RGB only. Alpha is resampled separately.
    func upscale(_ image: CGImage, policy: ComputeChoice) async throws -> Data {
      guard id == "x2", ready, image.width <= 1920, image.height <= 1920,
        image.width * image.height <= 2_100_000
      else { throw Failure(error: "limit") }
      try Self.checkBudget(720 << 20)
      let w = image.width
      let h = image.height
      let fmt = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
      guard let rgb = CGColorSpace(name: CGColorSpace.sRGB),
        let src = CGContext(
          data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: rgb,
          bitmapInfo: fmt),
        let dst = CGContext(
          data: nil, width: w * 2, height: h * 2, bitsPerComponent: 8, bytesPerRow: w * 8,
          space: rgb, bitmapInfo: fmt),
        let px = src.data?.assumingMemoryBound(to: UInt8.self),
        let out = dst.data?.assumingMemoryBound(to: UInt8.self)
      else { throw Failure(error: "pressure") }
      src.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
      dst.interpolationQuality = .high
      dst.draw(image, in: CGRect(x: 0, y: 0, width: w * 2, height: h * 2))
      let model = try MLModel(
        contentsOf: root.appendingPathComponent("Model.mlmodelc"),
        configuration: policy.configuration)
      let tile = try MLMultiArray(shape: [1, 3, 128, 128], dataType: .float16)
      let input = tile.dataPointer.assumingMemoryBound(to: Float16.self)
      var result = [SIMD4<Float>](repeating: .zero, count: w * h * 4)
      let ramp = (0..<192).map { min(1, (Float(min($0, 191 - $0)) + 0.5) / 32) }
      for y in stride(from: 0, to: h, by: 80) {
        for x in stride(from: 0, to: w, by: 80) {
          try Self.checkBudget(180 << 20)
          try autoreleasepool {
            for j in 0..<128 {
              for i in 0..<128 {
                let index =
                  (min(h - 1, max(0, y + j - 16)) * w + min(w - 1, max(0, x + i - 16))) * 4
                let alpha = Float(max(1, px[index + 3]))
                for c in 0..<3 { input[c * 16384 + j * 128 + i] = Float16(Float(px[index + c]) / alpha) }
              }
            }
            let scaled = try Self.output(model, tile)
            let values = scaled.dataPointer.assumingMemoryBound(to: Float.self)
            for j in 0..<min(192, (h - y) * 2) {
              for i in 0..<min(192, (w - x) * 2) {
                let index = (j + 32) * 256 + i + 32
                let value = SIMD4<Float>(
                  values[index], values[index + 65536], values[index + 131072], 1)
                result[(y * 2 + j) * w * 2 + x * 2 + i] += value * (ramp[j] * ramp[i])
              }
            }
          }
        }
      }
      for (i, px) in result.enumerated() {
        guard px.w > 0 else { throw Failure(error: "model") }
        for c in 0..<3 {
          let v = px[c] / px.w
          guard v.isFinite else { throw Failure(error: "model") }
          out[4 * i + c] = UInt8((min(1, max(0, v)) * Float(out[4 * i + 3])).rounded())
        }
      }
      guard let frame = dst.makeImage() else { throw Failure(error: "model") }
      return try CanvasImage.encode(frame)
    }
  }
#endif
