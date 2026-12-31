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
  @EnvironmentObject private var center: ModelCenter
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.accessibilityReduceTransparency) private var opaque
  @Binding var expanded: Bool
  var close: () -> Void
  @State private var engines = [String: String]()
  @State private var engine = "CYCLES"
  @AppStorage("cyclesChoice") private var device = "AUTO"
  @State private var metal = "unavailable"
  @State private var outline = true
  @State private var lighting = "STUDIO"
  @State private var color = "MATERIAL"
  @State private var elapsed: Double?
  @State private var details = ""
  @State private var enhance = false
  private var busy: Bool { work != nil || center.locked }
  private var configuration: String {
    "\(engine)-\(device)-\(outline)-\(lighting)-\(color)-\(samples)-\(large)"
  }
  private var ratio: CGFloat {
    CGFloat(Double(scene.width) / Double(max(scene.height, 1)) * (scene.pixelAspect ?? 1))
  }
  private var valid: Bool {
    engines[engine] != nil && (engine != "CYCLES" || device != "METAL" || metal == "detected")
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Button {
          withAnimation(reduced ? nil : .snappy) { expanded.toggle() }
        } label: {
          Glyph(expanded ? "chevron.down" : "chevron.up", "Resize")
        }
        Spacer()
        Text("Export").font(.headline)
        Spacer()
        Button(action: close) { Glyph("xmark", "Close") }.disabled(work != nil)
          .accessibilityIdentifier("madar.exportClose")
      }.buttonStyle(.plain)
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if let preview {
            GeometryReader { geo in
              let w = min(geo.size.width, geo.size.height * ratio)
              Image(uiImage: preview).resizable()
                .frame(width: w, height: w / max(0.01, ratio))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(height: expanded ? 236 : 154)
              .background(.black, in: RoundedRectangle(cornerRadius: 16))
              .accessibilityLabel("Preview frame")
            if let elapsed {
              Text(details + " · " + String(format: "%.2f s", elapsed)).font(
                .footnote.monospacedDigit())
            }
            Picker("Preview", selection: $enhance) {
              Text("Raw").tag(false)
              Text("Enhance").tag(true)
            }.pickerStyle(.segmented)
            if enhance {
              Text("Use ComfyUI to upscale a copy. Raw export remains available.").font(
                .footnote)
            }
            StudioButton(photo: preview.cgImage)
            Button("Intelligence tools", systemImage: "sparkles") {
              center.start(scene, photo: preview.cgImage)
            }
          } else {
            IntelligenceButton()
            StudioButton()
          }
          Button("Preview frame", systemImage: "photo") { start(previewOnly: true) }
            .accessibilityIdentifier("madar.preview")
            .disabled(scene.camera.isEmpty || !valid)
          Picker("Render engine", selection: $engine) {
            ForEach(engines.keys.sorted(), id: \.self) { k in Text(engines[k] ?? k).tag(k) }
          }
          if engine == "CYCLES" {
            Picker("Render device", selection: $device) {
              Text("Automatic").tag("AUTO")
              Text("CPU").tag("CPU")
              if metal == "detected" { Text("Metal GPU · experimental").tag("METAL") }
            }
            if device == "AUTO" {
              Text("Automatic uses CPU until Metal is verified.").font(.footnote)
            }
            if metal != "detected" { Text("Metal · " + tr("error." + metal)).font(.footnote) }
            if device == "METAL" { Button("Use CPU") { device = "CPU" } }
          }
          if engine == "BLENDER_WORKBENCH" {
            Toggle("Outline", isOn: $outline)
            Picker("Light", selection: $lighting) {
              Text("Studio").tag("STUDIO")
              Text("Flat").tag("FLAT")
            }
            Picker("Color", selection: $color) {
              Text("Material").tag("MATERIAL")
              Text("Object").tag("OBJECT")
              Text("Random").tag("RANDOM")
            }
          } else if engine == "CYCLES" || engine == "BLENDER_EEVEE" {
            Stepper(tr("Samples") + "  \(samples)", value: $samples, in: 1...64)
          }
          Button("Keep settings in scene") { model.send("configureRender", options()) }
          LabeledContent(
            "Frame", value: "\(scene.frame) · " + String(format: "%.2f fps", scene.fps))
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
          if movie {
            Toggle("HEVC", isOn: $hevc)
            Text(tr("Silent video") + " · \(scene.first) – \(scene.last)")
          }
          if scene.camera.isEmpty { Text("Add a camera first") }
          if total > 1800 { Text("Shorten frame range") }
        }.padding(16).disabled(busy)
      }
      if work != nil {
        HStack {
          if movie && count > 0 {
            ProgressView(value: Double(count), total: Double(max(total, 1)))
          } else {
            ProgressView()
          }
          Text(status)
          Button("Cancel", role: .destructive) { work?.cancel() }.frame(minHeight: 44)
        }.padding(12)
      } else {
        Button {
          start(previewOnly: false)
        } label: {
          Label(
            count > 0 && movie ? tr("Resume") : tr("Export"), systemImage: "square.and.arrow.up"
          )
          .frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.borderedProminent).disabled(
          busy || !valid || scene.camera.isEmpty || total > 1800 || total < 1
        )
        .accessibilityIdentifier("madar.exportStart").padding(12)
      }
    }
    .background(
      opaque ? AnyShapeStyle(Color(uiColor: .systemBackground)) : AnyShapeStyle(.regularMaterial),
      in: RoundedRectangle(cornerRadius: 28, style: .continuous)
    )
    .task {
      do {
        let caps = try await model.call("engines")
        engines = caps.engines ?? [:]
        metal = caps.metalState ?? "unavailable"
        if let stored = scene.renderer, engines[stored] != nil { engine = stored }
        if device == "METAL" && metal != "detected" {
          device = "CPU"
          model.report(Failure(error: metal))
        }
      } catch { model.report(error) }
    }
    .onChange(of: configuration) { _, _ in
      reset()
      preview = nil
      elapsed = nil
    }
    .onChange(of: movie) { _, _ in reset() }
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
  private func options(_ extras: [String: Any] = [:]) -> [String: Any] {
    var args: [String: Any] = [
      "engine": engine, "device": device, "samples": samples, "outline": outline,
      "lighting": lighting, "color": color,
    ]
    args.merge(extras) { _, new in new }
    return args
  }
  private func start(previewOnly: Bool) {
    guard !busy, valid else { return }
    center.rendering = true
    center.trim()
    status = tr("Rendering")
    work = Task { @MainActor in
      defer {
        work = nil
        center.rendering = false
      }
      do {
        if previewOnly || !movie {
          let response = try await model.call(
            previewOnly ? "preview" : "png",
            options(["width": previewOnly ? 320 : width]))
          try Task.checkCancellation()
          if let path = response.output {
            elapsed = response.renderSeconds
            details = engines[engine] ?? engine
            if engine == "CYCLES" {
              details += device == "METAL" ? " · " + tr("Metal requested, unverified") : " · CPU"
            }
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
              "sequence", options(["job": job, "frame": f, "width": width]))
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
