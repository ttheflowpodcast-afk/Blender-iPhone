import AVFoundation
import ImageIO
import SwiftUI

enum FilmWriter {
  static func encode(_ frames: [URL], at output: URL, fps: Double, hevc: Bool) async throws {
    guard !frames.isEmpty, fps >= 1, fps <= 120 else { throw Failure(error: "range") }
    func read(_ url: URL) throws -> CGImage {
      guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
      else { throw Failure(error: "render") }
      return image
    }
    let first = try read(frames[0])
    let w = first.width
    let h = first.height
    let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
    let settings: [String: Any] = [
      AVVideoWidthKey: w, AVVideoHeightKey: h,
      AVVideoCodecKey: hevc ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
    ]
    guard writer.canApply(outputSettings: settings, forMediaType: .video) else {
      throw Failure(error: "codec")
    }
    let video = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    let pixels = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: video,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
      ])
    guard writer.canAdd(video) else { throw Failure(error: "codec") }
    writer.add(video)
    guard writer.startWriting() else { throw Failure(error: "codec") }
    var completed = false
    defer {
      if !completed {
        if writer.status == .writing { writer.cancelWriting() }
        try? FileManager.default.removeItem(at: output)
      }
    }
    writer.startSession(atSourceTime: .zero)
    func time(_ index: Int) -> CMTime {
      CMTime(seconds: Double(index) / fps, preferredTimescale: 60000)
    }
    for (index, url) in frames.enumerated() {
      try Task.checkCancellation()
      let deadline = ProcessInfo.processInfo.systemUptime + 15
      while !video.isReadyForMoreMediaData {
        guard writer.status == .writing, ProcessInfo.processInfo.systemUptime < deadline else {
          throw Failure(error: "codec")
        }
        try await Task.sleep(for: .milliseconds(10))
      }
      try autoreleasepool {
        let image = try read(url)
        var storage: CVPixelBuffer?
        guard image.width == w, image.height == h, let pool = pixels.pixelBufferPool,
          CVPixelBufferPoolCreatePixelBuffer(nil, pool, &storage) == kCVReturnSuccess,
          let buffer = storage,
          CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess
        else { throw Failure(error: "render") }
        do {
          defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
          guard
            let context = CGContext(
              data: CVPixelBufferGetBaseAddress(buffer), width: w, height: h, bitsPerComponent: 8,
              bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
              space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
                | CGImageAlphaInfo.premultipliedFirst.rawValue)
          else { throw Failure(error: "render") }
          context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        guard pixels.append(buffer, withPresentationTime: time(index)) else {
          throw Failure(error: "codec")
        }
      }
    }
    video.markAsFinished()
    writer.endSession(atSourceTime: time(frames.count))
    await writer.finishWriting()
    guard writer.status == .completed else { throw Failure(error: "codec") }
    let asset = AVURLAsset(url: output)
    let duration = try await asset.load(.duration)
    guard abs(duration.seconds - Double(frames.count) / fps) < 1 / fps else {
      throw Failure(error: "codec")
    }
    completed = true
  }
}

struct ExportPanel: View {
  @EnvironmentObject var model: SessionModel
  @Environment(\.scenePhase) var phase
  let scene: Snapshot
  @State private var movie = false
  @State private var hevc = false
  @State private var samples = 4
  @State private var large = false
  @State private var preview: UIImage?
  @State private var job = UUID().uuidString
  @State private var work: Task<Void, Never>?
  @State private var count = 0
  @State private var status = ""
  private var width: Int { scene.portrait ? (large ? 1080 : 720) : (large ? 1920 : 1280) }
  private var total: Int { movie ? (scene.last - scene.first + 1) : 1 }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      if let preview {
        Image(uiImage: preview).resizable().scaledToFit().frame(maxHeight: 160).clipShape(
          RoundedRectangle(cornerRadius: 16))
      }
      Button("Preview frame") { start(previewOnly: true) }.disabled(work != nil)
      HStack {
        Text("Cycles · CPU")
        Spacer()
        Text("\(scene.frame) · \(scene.fps, specifier:"%.2f") fps")
      }
      Group {
        Picker("Format", selection: $movie) {
          Text("PNG").tag(false)
          Text("MP4").tag(true)
        }.pickerStyle(.segmented)
        Picker("Resolution", selection: $large) {
          ForEach([false, true], id: \.self) { high in
            let w = scene.portrait ? (high ? 1080 : 720) : (high ? 1920 : 1280)
            let size = OutputSize.dimensions(
              width: w, sourceWidth: scene.width, sourceHeight: scene.height)
            Text(verbatim: "\(size.0) × \(size.1)").tag(high)
          }
        }.pickerStyle(.segmented).environment(\.layoutDirection, .leftToRight)
        Stepper(tr("Samples") + "  \(samples)", value: $samples, in: 1...64)
        if movie {
          Toggle("HEVC", isOn: $hevc)
          Text(tr("Silent video") + " · \(scene.first) – \(scene.last)")
        }
      }.disabled(work != nil)
      if work != nil {
        ProgressView(value: Double(count), total: Double(max(1, total)))
        HStack {
          Text(status)
          Spacer()
          Button("Cancel", role: .destructive) { work?.cancel() }
        }
      } else {
        Button {
          start(previewOnly: false)
        } label: {
          Label(
            count > 0 && movie ? tr("Resume") : tr("Export"), systemImage: "square.and.arrow.up"
          ).frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .disabled(scene.camera.isEmpty || total > 1800)
        if scene.camera.isEmpty { Text("Add a camera first") }
        if total > 1800 { Text("Shorten frame range") }
      }
    }
    .onChange(of: scene.mutation) { _, _ in
      work?.cancel()
      reset()
    }
    .onChange(of: samples) { _, _ in reset() }
    .onChange(of: large) { _, _ in reset() }
    .onChange(of: phase) { _, p in if p != .active { work?.cancel() } }
    .onDisappear { work?.cancel() }
  }
  private func reset() {
    job = UUID().uuidString
    count = 0
  }
  private func start(previewOnly: Bool) {
    guard work == nil else { return }
    work = Task { @MainActor in
      defer { work = nil }
      do {
        if previewOnly || !movie {
          let response = try await model.call(
            previewOnly ? "preview" : "png",
            ["width": previewOnly ? 320 : width, "samples": previewOnly ? 1 : samples])
          try Task.checkCancellation()
          if let path = response.output {
            preview = UIImage(contentsOfFile: path)
            if !previewOnly { model.share = URL(fileURLWithPath: path) }
          }
        } else {
          var paths = [URL]()
          for f in scene.first...scene.last {
            try Task.checkCancellation()
            guard model.state?.rev == scene.rev else { throw Failure(error: "stale") }
            status = "\(f) / \(scene.last)"
            let response = try await model.call(
              "sequence", ["job": job, "frame": f, "width": width, "samples": samples])
            guard let path = response.output else { throw Failure(error: "render") }
            paths.append(URL(fileURLWithPath: path))
            count = paths.count
          }
          status = tr("Encoding")
          let file = model.base.appendingPathComponent("Exports/" + UUID().uuidString + ".mp4")
          try await FilmWriter.encode(paths, at: file, fps: scene.fps, hevc: hevc)
          model.share = file
          reset()
        }
        feedback(.success)
      } catch { model.report(error) }
    }
  }
}
