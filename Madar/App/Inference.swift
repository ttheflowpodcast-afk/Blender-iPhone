import CoreGraphics
import CoreML
import CoreVideo
import CryptoKit
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os

enum ComputeChoice: String, CaseIterable, Codable, Sendable {
  case automatic = "Automatic"
  case neural = "ANE + CPU"
  case graphics = "GPU + CPU"
  case cpu = "CPU"
  var configuration: MLModelConfiguration {
    let config = MLModelConfiguration()
    switch self {
    case .automatic: config.computeUnits = .all
    case .neural: config.computeUnits = .cpuAndNeuralEngine
    case .graphics: config.computeUnits = .cpuAndGPU
    case .cpu: config.computeUnits = .cpuOnly
    }
    return config
  }
}

struct LocalPrediction: Sendable {
  let width, height: Int
  let values: [Float]
  let tags: [String]
  let elapsed: Double
  let classes: [Int]
  func png(invert: Bool, low: Double, high: Double, category: Int, feather: Bool) throws -> Data {
    guard width > 0, height > 0, width * height == values.count, high > low else {
      throw Failure(error: "model")
    }
    var pixels = [UInt16]()
    pixels.reserveCapacity(values.count)
    let scale = Float(high - low)
    for (i, value) in values.enumerated() {
      var v = min(1, max(0, (value - Float(low)) / scale))
      if !classes.isEmpty {
        v = Int(value) == category ? 1 : 0
        if feather && i % width > 0 && i % width < width - 1 && i >= width
          && i < values.count - width
        {
          v =
            (2 * v
              + [i - 1, i + 1, i - width, i + width].reduce(Float.zero) {
                $0 + (Int(values[$1]) == category ? 1 : 0)
              }) / 6
        }
      }
      pixels.append(UInt16(((invert ? 1 - v : v) * 65535).rounded()))
    }
    let data = pixels.withUnsafeBytes { Data($0) }
    let output = NSMutableData()
    guard let provider = CGDataProvider(data: data as CFData),
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 16, bitsPerPixel: 16,
        bytesPerRow: width * 2, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: .byteOrder16Little,
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
      let dest = CGImageDestinationCreateWithData(
        output as CFMutableData, UTType.png.identifier as CFString, 1, nil)
    else { throw Failure(error: "model") }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw Failure(error: "model") }
    return output as Data
  }
}

struct ModelReport: Codable, Sendable {
  let model, version, requested, os, devices, plan, measured, thermal, build, hardware: String
  let loadMS, medianMS, p95MS, cpuDifference: Double
  let samples, peakBytes: Int
  let date: Date
  func qualifies(for entry: CatalogModel) -> Bool {
    let tolerance =
      entry.task == "depth"
      ? 0.015 : (entry.task == "mask" ? 0.01 : (entry.task == "search" ? 0.001 : 0.0))
    return model == entry.id && version == entry.version && os == Inference.system
      && hardware == Inference.machine && samples >= 20 && cpuDifference <= tolerance
      && medianMS > 0 && p95MS.isFinite && thermal == "0"
  }
}

actor Inference {
  private var loaded: (String, MLModel)?
  private var pool: CVPixelBufferPool?
  private var poolWidth = 0
  private let log = OSLog(subsystem: "org.madar.editor", category: "LocalModel")
  private let disk = ModelStorage.shared
  static var system: String { ProcessInfo.processInfo.operatingSystemVersionString }
  static var machine: String {
    var info = utsname()
    uname(&info)
    return withUnsafeBytes(of: &info.machine) {
      String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self)
    }
  }
  static func deviceName(_ device: MLComputeDevice) -> String {
    switch device {
    case .cpu: return "CPU"
    case .gpu: return "GPU"
    case .neuralEngine: return "ANE"
    @unknown default: return "?"
    }
  }
  static var devices: String {
    MLModel.availableComputeDevices.map(deviceName).joined(separator: ", ")
  }
  func release() {
    loaded = nil
    pool = nil
    poolWidth = 0
  }
  private func checkResources() throws {
    try Task.checkCancellation()
    guard ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue,
      os_proc_available_memory() > 180 << 20
    else { throw Failure(error: "pressure") }
  }
  private func load(_ entry: CatalogModel, at folder: URL, policy: ComputeChoice) throws -> MLModel
  {
    let key = folder.lastPathComponent + policy.rawValue
    if let cached = loaded, cached.0 == key { return cached.1 }
    release()
    try checkResources()
    os_signpost(.begin, log: log, name: "Load")
    defer { os_signpost(.end, log: log, name: "Load") }
    let model = try MLModel(
      contentsOf: folder.appendingPathComponent("Model.mlmodelc"),
      configuration: policy.configuration)
    let d = model.modelDescription
    let outputs = d.outputDescriptionsByName
    guard d.inputDescriptionsByName.count == 1,
      let c = d.inputDescriptionsByName["image"]?.imageConstraint,
      c.pixelsWide == entry.width, c.pixelsHigh == entry.height,
      c.pixelFormatType == kCVPixelFormatType_32BGRA,
      let out = outputs[entry.output]
    else { throw Failure(error: "shape") }
    switch entry.task {
    case "depth":
      guard let c = out.imageConstraint, c.pixelsWide == entry.width, c.pixelsHigh == entry.height,
        c.pixelFormatType == kCVPixelFormatType_OneComponent16Half
      else { throw Failure(error: "shape") }
    case "tags":
      guard out.type == .string, outputs["classLabel_probs"]?.type == .dictionary else {
        throw Failure(error: "shape")
      }
    case "search":
      guard let c = out.multiArrayConstraint, c.dataType == .float32,
        c.shape.map(\.intValue) == [768]
      else { throw Failure(error: "shape") }
    case "mask":
      guard let c = out.multiArrayConstraint, c.dataType == .int32,
        c.shape.map(\.intValue) == [entry.height, entry.width]
      else { throw Failure(error: "shape") }
    default: throw Failure(error: "unsupported")
    }
    loaded = (key, model)
    return model
  }

  static func photo(_ url: URL) throws -> CGImage {
    let grant = url.startAccessingSecurityScopedResource()
    defer { if grant { url.stopAccessingSecurityScopedResource() } }
    var error: NSError?
    var result: CGImage?
    NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &error) {
      file in
      guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return }
      result = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: 2048,
          kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }
    guard let result, error == nil else { throw Failure(error: "provider") }
    return result
  }

  private func input(_ photo: CGImage, _ e: CatalogModel) throws -> (
    CVPixelBuffer, Int, Int, Int, Int
  ) {
    let w = e.width
    let h = e.height
    if poolWidth != w || pool == nil {
      let attrs: [String: Any] = [
        kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferCGImageCompatibilityKey as String: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
        kCVPixelBufferMetalCompatibilityKey as String: true,
        kCVPixelBufferIOSurfacePropertiesKey as String: [:],
      ]
      guard CVPixelBufferPoolCreate(nil, nil, attrs as CFDictionary, &pool) == kCVReturnSuccess
      else {
        throw Failure(error: "pressure")
      }
      poolWidth = w
    }
    var storage: CVPixelBuffer?
    guard let pool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &storage) == kCVReturnSuccess,
      let pixel = storage, CVPixelBufferLockBaseAddress(pixel, []) == kCVReturnSuccess
    else { throw Failure(error: "pressure") }
    defer { CVPixelBufferUnlockBaseAddress(pixel, []) }
    guard let color = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(
        data: CVPixelBufferGetBaseAddress(pixel), width: w, height: h, bitsPerComponent: 8,
        bytesPerRow: CVPixelBufferGetBytesPerRow(pixel), space: color,
        bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
          | CGImageAlphaInfo.noneSkipFirst.rawValue)
    else { throw Failure(error: "model") }
    let scale = min(Double(w) / Double(photo.width), Double(h) / Double(photo.height))
    let pw = max(1, Int((Double(photo.width) * scale).rounded()))
    let ph = max(1, Int((Double(photo.height) * scale).rounded()))
    let x = (w - pw) / 2
    let y = (h - ph) / 2
    ctx.setFillColor(gray: 0, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    ctx.interpolationQuality = .high
    ctx.draw(photo, in: CGRect(x: x, y: h - ph - y, width: pw, height: ph))
    return (pixel, x, y, pw, ph)
  }

  private func predict(_ e: CatalogModel, model: MLModel, photo: CGImage) throws -> LocalPrediction
  {
    try checkResources()
    os_signpost(.begin, log: log, name: "Prepare")
    let (buffer, x, y, w, h) = try input(photo, e)
    let features = try MLDictionaryFeatureProvider(dictionary: [
      "image": MLFeatureValue(pixelBuffer: buffer)
    ])
    os_signpost(.end, log: log, name: "Prepare")
    let start = ProcessInfo.processInfo.systemUptime
    os_signpost(.begin, log: log, name: "Predict")
    let output = try model.prediction(from: features)
    os_signpost(.end, log: log, name: "Predict")
    let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
    try Task.checkCancellation()
    os_signpost(.begin, log: log, name: "Postprocess")
    defer { os_signpost(.end, log: log, name: "Postprocess") }
    guard let value = output.featureValue(for: e.output) else { throw Failure(error: "shape") }
    var values = [Float]()
    var tags = [String]()
    var classes = [Int]()
    values.reserveCapacity(w * h)
    if e.task == "depth" {
      guard let pixel = value.imageBufferValue, CVPixelBufferGetWidth(pixel) == e.width,
        CVPixelBufferGetHeight(pixel) == e.height,
        CVPixelBufferGetPixelFormatType(pixel) == kCVPixelFormatType_OneComponent16Half,
        CVPixelBufferLockBaseAddress(pixel, .readOnly) == kCVReturnSuccess
      else { throw Failure(error: "shape") }
      defer { CVPixelBufferUnlockBaseAddress(pixel, .readOnly) }
      guard let bytes = CVPixelBufferGetBaseAddress(pixel) else { throw Failure(error: "shape") }
      for row in y..<y + h {
        let line = bytes.advanced(by: row * CVPixelBufferGetBytesPerRow(pixel)).assumingMemoryBound(
          to: Float16.self)
        for col in x..<x + w { values.append(Float(line[col])) }
      }
      guard values.allSatisfy(\.isFinite) else { throw Failure(error: "model") }
    } else if e.task == "search" {
      guard let v = value.multiArrayValue, v.count == 768, v.dataType == .float32 else {
        throw Failure(error: "shape")
      }
      values = (0..<768).map { v[$0].floatValue }
      let norm = values.reduce(Float.zero) { $0 + $1 * $1 }.squareRoot()
      guard norm.isFinite, norm > 0 else { throw Failure(error: "model") }
      values = values.map { $0 / norm }
    } else if e.task == "mask" {
      guard let grid = value.multiArrayValue, grid.shape.map(\.intValue) == [e.height, e.width],
        grid.dataType == .int32
      else { throw Failure(error: "shape") }
      let stride = grid.strides.map(\.intValue)
      let ptr = grid.dataPointer.assumingMemoryBound(to: Int32.self)
      var found = Set<Int>()
      for row in y..<y + h {
        for col in x..<x + w {
          let label = Int(ptr[row * stride[0] + col * stride[1]])
          guard e.labels.indices.contains(label) else { throw Failure(error: "shape") }
          found.insert(label)
          values.append(Float(label))
        }
      }
      classes = found.sorted()
    } else {
      guard let probs = output.featureValue(for: "classLabel_probs")?.dictionaryValue,
        !probs.isEmpty, probs.values.allSatisfy({ $0.doubleValue.isFinite })
      else { throw Failure(error: "model") }
      tags = probs.sorted { $0.value.doubleValue > $1.value.doubleValue }.prefix(5).compactMap {
        $0.key as? String
      }
      guard !tags.isEmpty, tags.contains(value.stringValue) else { throw Failure(error: "model") }
    }
    return LocalPrediction(
      width: w, height: h, values: values, tags: tags, elapsed: ms, classes: classes)
  }

  func install(_ e: CatalogModel, input: URL, local: Bool, policy: ComputeChoice) throws
    -> Installation
  {
    try checkResources()
    guard disk.hasSpace(e) else { throw Failure(error: "space") }
    let fm = FileManager.default
    let folder = disk.file(UUID().uuidString)
    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    var done = false
    defer {
      if !done {
        release()
        try? fm.removeItem(at: folder)
      }
    }
    let staging = folder.appendingPathComponent(".staging")
    try Data().write(to: staging)
    let source = folder.appendingPathComponent(e.localName)
    if local {
      let grant = input.startAccessingSecurityScopedResource()
      defer { if grant { input.stopAccessingSecurityScopedResource() } }
      var failure: Error?
      var coordination: NSError?
      NSFileCoordinator().coordinate(
        readingItemAt: input, options: .withoutChanges, error: &coordination
      ) { file in
        do { try PinnedModel.stage(file, to: source, model: e) } catch { failure = error }
      }
      if let failure { throw failure }
      if let coordination { throw coordination }
    } else {
      try PinnedModel.stage(input, to: source, model: e)
    }
    try Task.checkCancellation()
    release()
    let tmp = try MLModel.compileModel(at: source)
    defer { try? fm.removeItem(at: tmp) }
    try fm.moveItem(at: tmp, to: folder.appendingPathComponent("Model.mlmodelc"))
    let model = try load(e, at: folder, policy: policy)
    guard let test = Bundle.main.url(forResource: "Kora", withExtension: "png") else {
      throw Failure(error: "model")
    }
    let result = try predict(e, model: model, photo: Self.photo(test))
    if e.task == "depth" {
      guard let low = result.values.min(), let high = result.values.max(), high - low > 0.01 else {
        throw Failure(error: "model")
      }
    }
    try Task.checkCancellation()
    var size = 0
    if let files = fm.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) {
      for case let url as URL in files {
        size += (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
      }
    }
    let record = Installation(
      key: e.key, folder: folder.lastPathComponent, system: Self.system, tested: Date(),
      local: local, bytes: size)
    try disk.activate([record] + disk.versions(e), model: e)
    done = true
    try? fm.removeItem(at: staging)
    return record
  }

  func run(_ e: CatalogModel, photo: CGImage, policy: ComputeChoice, benchmark: Bool) async throws
    -> (LocalPrediction, ModelReport?)
  {
    guard let item = disk.versions(e).first else { throw Failure(error: "model") }
    let folder = disk.file(item.folder)
    if benchmark { release() }
    let start = ProcessInfo.processInfo.systemUptime
    let model = try load(e, at: folder, policy: policy)
    let loadMS = (ProcessInfo.processInfo.systemUptime - start) * 1000
    var prediction = try predict(e, model: model, photo: photo)
    guard benchmark else { return (prediction, nil) }
    let plan = try? await MLComputePlan.load(
      contentsOf: folder.appendingPathComponent("Model.mlmodelc"),
      configuration: policy.configuration)
    var usage = [String: Int]()
    if let plan {
      switch plan.modelStructure {
      case .program(let program):
        for f in program.functions.values {
          for op in f.block.operations {
            if let d = plan.deviceUsage(for: op) {
              usage[Self.deviceName(d.preferred), default: 0] += 1
            }
          }
        }
      case .neuralNetwork(let network):
        for layer in network.layers {
          if let d = plan.deviceUsage(for: layer) {
            usage[Self.deviceName(d.preferred), default: 0] += 1
          }
        }
      default: break
      }
    }
    var times = [Double]()
    for i in 0..<22 {
      prediction = try autoreleasepool { try predict(e, model: model, photo: photo) }
      if i >= 2 { times.append(prediction.elapsed) }
    }
    times.sort()
    release()
    let cpu = try load(e, at: folder, policy: .cpu)
    let baseline = try predict(e, model: cpu, photo: photo)
    let delta = zip(baseline.values, prediction.values).reduce(0.0) {
      $0 + (e.task == "mask" ? ($1.0 == $1.1 ? 0.0 : 1.0) : Double(abs($1.0 - $1.1)))
    }
    let error =
      e.task == "tags"
      ? (prediction.tags.first == baseline.tags.first ? 0.0 : 1.0)
      : delta / Double(max(1, baseline.values.count))
    var stats = rusage()
    getrusage(RUSAGE_SELF, &stats)
    let report = ModelReport(
      model: e.id, version: e.version, requested: policy.rawValue, os: Self.system,
      devices: Self.devices,
      plan: usage.isEmpty
        ? "Unverified" : usage.keys.sorted().map { "\($0) \(usage[$0]!)" }.joined(separator: ", "),
      measured: "Unverified", thermal: String(ProcessInfo.processInfo.thermalState.rawValue),
      build: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?",
      hardware: Self.machine,
      loadMS: loadMS, medianMS: (times[9] + times[10]) / 2, p95MS: times[18], cpuDifference: error,
      samples: 20, peakBytes: Int(stats.ru_maxrss), date: Date())
    return (prediction, report)
  }
}

struct MatchResult: Identifiable {
  let id: Int, name: String, score: Float
}
extension Inference {
  func similar(_ entry: CatalogModel, photo: CGImage, files: [URL], policy: ComputeChoice) throws
    -> [MatchResult]
  {
    guard entry.task == "search", !files.isEmpty, files.count <= 100,
      let item = disk.versions(entry).first, item.key == entry.key
    else { throw Failure(error: "model") }
    let model = try load(entry, at: disk.file(item.folder), policy: policy)
    let query = try predict(entry, model: model, photo: photo).values
    let dir = disk.file(entry.id + ".vectors").appendingPathComponent(entry.key)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var matches = [MatchResult]()
    for (id, url) in files.enumerated() {
      try Task.checkCancellation()
      let score: Float = try autoreleasepool {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
          (1...32 << 20).contains(size)
        else { throw Failure(error: "size") }
        let data = try Data(contentsOf: url)
        guard data.count == size else { throw Failure(error: "provider") }
        let key = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let file = dir.appendingPathComponent(key)
        let v: [Float]
        if let saved = try? Data(contentsOf: file),
          let cached = try? JSONDecoder().decode([Float].self, from: saved),
          cached.count == 768, abs(cached.reduce(Float.zero) { $0 + $1 * $1 } - 1) < 0.001
        {
          v = cached
        } else {
          guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(
              source, 0,
              [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048,
              ] as CFDictionary)
          else { throw Failure(error: "provider") }
          v = try predict(entry, model: model, photo: image).values
          try JSONEncoder().encode(v).write(to: file, options: .atomic)
        }
        return min(1, max(-1, zip(v, query).reduce(Float.zero) { $0 + $1.0 * $1.1 }))
      }
      matches.append(.init(id: id, name: url.lastPathComponent, score: score))
    }
    return matches.sorted { $0.score > $1.score }
  }
}
