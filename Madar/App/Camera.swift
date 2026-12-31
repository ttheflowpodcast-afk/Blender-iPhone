import ARKit
import AVFoundation
import CoreMotion
import SwiftUI

@MainActor final class MotionCamera: NSObject, ObservableObject, ARSessionDelegate {
  @Published var running = false
  @Published var recording = false
  @Published var hasTake = false
  @Published var waiting = false
  @Published var gain = 1.0
  @Published var seconds = 0.0
  @Published var message = ""
  private let ar = ARSession()
  private let motion = CMMotionManager()
  private var basis: [Double]?
  private var last: [Double]?
  private var samples = [[Double]]()
  private var orientation = UIInterfaceOrientation.portrait
  private var lastPreview = 0.0
  private weak var model: SessionModel?
  private var screen: UIInterfaceOrientation {
    (UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive }
      as? UIWindowScene)?.effectiveGeometry.interfaceOrientation ?? .portrait
  }

  func start(_ owner: SessionModel, spatial: Bool) async {
    guard !waiting && !running && !hasTake else { return }
    waiting = true
    defer { waiting = false }
    model = owner
    if spatial {
      guard ARWorldTrackingConfiguration.isSupported,
        await AVCaptureDevice.requestAccess(for: .video)
      else {
        message = tr("Use rotation or manual controls")
        return
      }
    } else if !motion.isDeviceMotionAvailable {
      message = tr("Use manual controls")
      return
    }
    guard owner.panel == .camera, UIApplication.shared.applicationState == .active else { return }
    do { _ = try await owner.call("track") } catch {
      owner.report(error)
      return
    }
    if owner.panel != .camera {
      owner.send("stop")
      return
    }
    orientation = screen
    running = true
    message = tr("Calibrating")
    samples = []
    last = nil
    basis = nil
    lastPreview = 0
    if spatial {
      ar.delegateQueue = .main
      ar.delegate = self
      ar.run(ARWorldTrackingConfiguration(), options: [.resetTracking, .removeExistingAnchors])
    } else {
      motion.deviceMotionUpdateInterval = 1 / 60
      motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) {
        [weak self] data, error in
        guard let data, error == nil else {
          Task { @MainActor in self?.interrupt() }
          return
        }
        let q = data.attitude.quaternion
        let t = data.timestamp
        Task { @MainActor in
          guard let self else { return }
          let z: Double
          switch self.orientation {
          case .landscapeLeft: z = .pi / 2
          case .landscapeRight: z = -.pi / 2
          case .portraitUpsideDown: z = .pi
          default: z = 0
          }
          let r =
            simd_quatd(ix: q.x, iy: q.y, iz: q.z, r: q.w) * simd_quatd(angle: z, axis: [0, 0, 1])
          self.append([t, 0, 0, 0, r.real, r.imag.x, r.imag.y, r.imag.z])
        }
      }
    }
  }
  nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
    MainActor.assumeIsolated {
      guard running else { return }
      guard case .normal = frame.camera.trackingState else {
        if last != nil { interrupt() }
        return
      }
      let world = frame.camera.viewMatrix(for: orientation).inverse
      let p = world.columns.3
      let q = simd_quatf(world).normalized
      append([
        frame.timestamp, Double(p.x), Double(p.y), Double(p.z), Double(q.real), Double(q.imag.x),
        Double(q.imag.y), Double(q.imag.z),
      ])
    }
  }
  nonisolated func sessionWasInterrupted(_ session: ARSession) {
    Task { @MainActor in interrupt() }
  }
  nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
    Task { @MainActor in interrupt() }
  }
  private func append(_ row: [Double]) {
    guard running else { return }
    if orientation != screen {
      interrupt()
      return
    }
    if let last {
      let dt = row[0] - last[0]
      if dt > 0.25 || dt <= 0 {
        interrupt()
        return
      }
      if dt < 1 / 65 { return }
    }
    last = row
    if basis == nil {
      basis = row
      message = tr("Tracking")
    }
    if recording, let first = samples.first {
      samples.append(row)
      seconds = row[0] - first[0]
      if samples.count >= 3500 {
        stop()
        return
      }
    }
    if let basis, row[0] - lastPreview > 1 / 31 {
      lastPreview = row[0]
      model?.send("pose", ["rows": [basis, row], "gain": gain])
    }
  }
  func record() {
    guard let last, running else { return }
    samples = [last]
    basis = last
    seconds = 0
    recording = true
    feedback()
  }
  func center() { basis = last }
  func stop() {
    guard running else { return }
    running = false
    ar.pause()
    motion.stopDeviceMotionUpdates()
    recording = false
    model?.send("stop")
    hasTake = samples.count >= 2
    message = ""
    feedback()
  }
  func interrupt() {
    if running {
      stop()
      message = tr("Tracking interrupted")
    }
  }
  func commit() {
    guard let model, hasTake else { return }
    model.run {
      _ = try await model.call("take", ["rows": self.samples, "gain": self.gain, "smooth": 0.035])
      self.discard()
      model.panel = .timeline
    }
  }
  func discard() {
    samples = []
    hasTake = false
    message = ""
  }
}

struct CameraPanel: View {
  let scene: Snapshot
  @ObservedObject var camera: MotionCamera
  @EnvironmentObject var model: SessionModel
  @State private var explain = false
  @State private var manual = false
  var body: some View {
    ZStack {
      VStack(spacing: 8) {
        if camera.recording {
          Text(String(format: "●  %.1f s", camera.seconds)).bold().monospacedDigit().padding(12)
            .background(.red, in: Capsule()).foregroundStyle(.white)
        }
        Spacer()
        if !camera.message.isEmpty {
          Text(camera.message).font(.callout).padding(10).modifier(Floating())
        }
        if scene.camera.isEmpty {
          Button("Add camera") { model.send("camera") }.buttonStyle(.borderedProminent).controlSize(
            .large)
        } else if camera.hasTake {
          HStack {
            Button("Discard", role: .destructive) { camera.discard() }
            Button("Keep take") { camera.commit() }.buttonStyle(.borderedProminent)
          }.controlSize(.large).padding(8).modifier(Floating())
        } else if camera.running {
          if !camera.recording {
            HStack {
              Text("Sensitivity")
              Slider(value: $camera.gain, in: 0.1...3)
              Text(camera.gain, format: .number.precision(.fractionLength(1))).monospacedDigit()
            }.padding(14).modifier(Floating())
          }
          HStack(spacing: 24) {
            if !camera.recording {
              Button {
                camera.center()
              } label: {
                Glyph("viewfinder", "Recenter")
              }
            }
            Button {
              if camera.recording { camera.stop() } else { camera.record() }
            } label: {
              Image(systemName: camera.recording ? "stop.circle.fill" : "record.circle").font(
                .system(size: 62)
              ).foregroundStyle(.red)
            }.accessibilityLabel(Text(camera.recording ? tr("Stop") : tr("Record")))
            if !camera.recording {
              Button {
                camera.stop()
              } label: {
                Glyph("xmark", "Stop")
              }
            }
          }.padding(10).modifier(Floating(radius: 48))
        } else {
          VStack(spacing: 4) {
            HStack(spacing: 0) {
              Menu {
                Button("9:16") { model.send("aspect", ["portrait": true]) }
                Button("16:9") { model.send("aspect", ["portrait": false]) }
              } label: {
                Text(verbatim: OutputSize.ratio(scene.width, scene.height))
                  .environment(\.layoutDirection, .leftToRight).lineLimit(1)
                  .minimumScaleFactor(0.7).frame(minWidth: 60, maxWidth: 112, minHeight: 44)
              }
              ForEach([24, 35, 50, 85], id: \.self) { lens in
                Button {
                  model.send("lens", ["value": lens])
                } label: {
                  Text("\(lens)").frame(width: 44, height: 44).background(
                    Int(scene.lens) == lens ? Color.blue : .clear, in: Circle()
                  )
                  .foregroundStyle(Int(scene.lens) == lens ? Color.white : .primary)
                }.accessibilityLabel("\(lens) mm")
              }
            }.font(.headline.monospacedDigit())
            HStack(spacing: 10) {
              Button {
                manual = true
              } label: {
                Glyph("move.3d", "Manual camera")
              }
              Button("Rotation") { Task { await camera.start(model, spatial: false) } }
              Button("Spatial tracking") { explain = true }.buttonStyle(.borderedProminent)
            }.controlSize(.large).disabled(camera.waiting)
          }.padding(6).modifier(Floating())
        }
      }
    }
    .padding(.bottom, camera.running || camera.hasTake ? 4 : 66)
    .confirmationDialog("Manual camera", isPresented: $manual) {
      ForEach(["X", "Y", "Z"], id: \.self) { axis in
        ForEach([-1, 1], id: \.self) { sign in
          Button(axis + (sign < 0 ? " −10 cm" : " +10 cm")) {
            model.send("stage")
            model.send(
              "transform",
              ["tool": "move", "axis": axis, "local": true, "value": Double(sign) * 0.1])
          }
        }
      }
    }
    .confirmationDialog(
      "Use camera for motion? No images are saved.", isPresented: $explain,
      titleVisibility: .visible
    ) {
      Button("Start") { Task { await camera.start(model, spatial: true) } }
    }
  }
}

struct TimelinePanel: View {
  @EnvironmentObject var model: SessionModel
  let scene: Snapshot
  @State private var offset = 1
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        Button {
          model.send("key")
        } label: {
          Glyph("diamond.fill", "Keyframe")
        }
        Button {
          model.send("frame", ["value": scene.first])
        } label: {
          Glyph("backward.end.fill", "First frame")
        }
        Button {
          model.playing.toggle()
        } label: {
          Glyph(model.playing ? "pause.fill" : "play.fill", "Play")
        }
        Text("\(scene.frame) / \(scene.last)").monospacedDigit().font(.caption).frame(
          maxWidth: .infinity)
        Menu {
          ForEach([-1, 1, -5, 5], id: \.self) { delta in
            Button(String(format: "%+d", delta)) {
              model.send("shiftKey", ["value": scene.frame + delta])
            }
          }
          ForEach(["LINEAR", "BEZIER", "CONSTANT"], id: \.self) { kind in
            Button(tr(kind)) { model.send("interpolation", ["kind": kind]) }
          }
        } label: {
          Glyph("slider.horizontal.3", "Edit key")
        }
      }
      if scene.last > scene.first {
        Slider(
          value: Binding(
            get: { Double(scene.frame) },
            set: {
              model.playing = false
              model.send("frame", ["value": Int($0)])
            }), in: Double(scene.first)...Double(scene.last), step: 1
        )
        .accessibilityLabel("Frame")
      }
      ScrollView {
        ForEach(scene.tracks) { track in
          HStack {
            Text(track.name).lineLimit(1).font(.caption.bold()).frame(
              width: 80, alignment: .leading)
            GeometryReader { proxy in
              ZStack {
                Capsule().fill(Color.blue.opacity(0.19)).frame(height: 18)
                Canvas { context, size in
                  let unit = size.width / CGFloat(max(1, scene.last - scene.first))
                  for frame in track.frames {
                    let x = unit * CGFloat(frame - scene.first)
                    let y = size.height / 2
                    var diamond = Path()
                    diamond.move(to: CGPoint(x: x, y: y - 5))
                    diamond.addLine(to: CGPoint(x: x + 5, y: y))
                    diamond.addLine(to: CGPoint(x: x, y: y + 5))
                    diamond.addLine(to: CGPoint(x: x - 5, y: y))
                    diamond.closeSubpath()
                    context.fill(diamond, with: .color(frame == scene.frame ? .orange : .blue))
                  }
                  context.fill(
                    Path(
                      CGRect(
                        x: CGFloat(scene.frame - scene.first) * unit, y: 0, width: 2,
                        height: size.height)), with: .color(.orange))
                }
              }.contentShape(Rectangle()).onTapGesture { pt in
                let f =
                  scene.first + Int(pt.x / proxy.size.width * CGFloat(scene.last - scene.first))
                model.send("select", ["name": track.name])
                if let key = track.frames.min(by: { abs($0 - f) < abs($1 - f) }) {
                  model.send("frame", ["value": key])
                }
              }
            }.frame(height: 44)
          }
        }
      }
    }.environment(\.layoutDirection, .leftToRight).padding(.horizontal, 14).modifier(Floating())
      .task(id: model.playing) {
        guard model.playing else { return }
        let start = ProcessInfo.processInfo.systemUptime
        let initial = scene.frame
        while !Task.isCancelled && model.playing {
          let elapsed = ProcessInfo.processInfo.systemUptime - start
          let value =
            scene.first + (initial - scene.first + Int(elapsed * scene.fps))
            % max(1, scene.last - scene.first + 1)
          model.send("frame", ["value": value])
          try? await Task.sleep(for: .milliseconds(16))
        }
      }
  }
}
