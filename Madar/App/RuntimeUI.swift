import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct RuntimeDetail: View {
  let item: RuntimeModel
  @EnvironmentObject private var models: ModelCenter
  @State private var pick = false
  @State private var remove = false
  @State private var work: Task<Void, Never>?
  var body: some View {
    Form {
      Section {
        Text(item.runtime)
        Text(tr("runtime." + item.id)).foregroundStyle(.secondary)
        if let url = URL(string: item.source) { Link(item.license, destination: url) }
        LabeledContent("Version", value: String(item.revision.prefix(12)))
        LabeledContent(
          "Source on disk",
          value: ByteCountFormatter.string(fromByteCount: Int64(item.bytes), countStyle: .file))
        DisclosureGroup("SHA-256") {
          ForEach(item.files, id: \.name) { file in
            Text(file.name).font(.caption)
            Text(file.sha256).font(.caption.monospaced()).textSelection(.enabled)
          }
        }
      }
      Section {
        if work != nil {
          ProgressView()
          Button("Cancel", role: .cancel) { work?.cancel() }
        } else if item.ready {
          Label("Verified files", systemImage: "checkmark.shield")
          Button("Delete model", role: .destructive) { remove = true }.disabled(models.locked)
        } else if item.supported {
          Button("Import from Files", systemImage: "folder") { pick = true }.disabled(models.locked)
        } else {
          Text("Runtime unavailable in this build")
        }
      } footer: {
        Text("Device inference unverified. Models are optional.")
      }
    }
    .navigationTitle(item.title).navigationBarTitleDisplayMode(.inline)
    .fileImporter(
      isPresented: $pick, allowedContentTypes: item.id == "qwen" ? [.data] : [.folder, .package]
    ) { result in
      guard case .success(let url) = result, !models.locked else { return }
      work = Task {
        defer { work = nil }
        do {
          try await models.reserve(item.id)
          defer { models.current = nil }
          try await item.install(url)
          feedback(.success)
        } catch { models.fail(error) }
      }
    }
    .confirmationDialog("Delete model?", isPresented: $remove, titleVisibility: .visible) {
      Button("Delete model", role: .destructive) {
        guard !models.locked else { return }
        do {
          try FileManager.default.removeItem(at: item.root)
          feedback(.success)
        } catch { models.fail(error) }
      }
    }
    .onDisappear { work?.cancel() }
  }
}

struct VoiceDraft: View {
  let model: RuntimeModel
  @Binding var text: String
  @EnvironmentObject private var center: ModelCenter
  @Environment(\.scenePhase) private var phase
  @State private var arabic = true
  @State private var pressed = false
  @State private var recorder: AVAudioRecorder?
  @State private var preparing: Task<Void, Never>?
  @State private var timer: Task<Void, Never>?
  @State private var transcription: Task<Void, Never>?
  @State private var recordingID = UUID()
  @State private var notice = ""
  var body: some View {
    Picker("Language", selection: $arabic) {
      Text("العربية").tag(true)
      Text("Automatic").tag(false)
    }.disabled(pressed || transcription != nil)
    HStack {
      Label(
        recorder == nil ? tr("Hold to speak") : tr("Recording"),
        systemImage: recorder == nil ? "mic" : "waveform"
      )
      .foregroundStyle(recorder == nil ? Color.accentColor : Color.red)
      .padding(12).contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0).onChanged { _ in if !pressed { begin() } }.onEnded {
          value in
          finish(accept: abs(value.translation.width) < 80 && abs(value.translation.height) < 80)
        }
      )
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { if pressed { finish(accept: true) } else { begin() } }
      if transcription != nil { ProgressView() }
      if pressed || transcription != nil {
        Button("Cancel", role: .cancel) { finish(accept: false) }
      }
    }
    if !notice.isEmpty { Text(notice).font(.footnote).foregroundStyle(.secondary) }
    Text("Release to transcribe. Slide away to cancel. Review the text first.").font(.footnote)
      .onChange(of: phase) { _, p in if p != .active { finish(accept: false) } }
      .onDisappear { finish(accept: false) }
  }
  @MainActor private func begin() {
    guard !center.locked, phase == .active, transcription == nil, model.ready else { return }
    pressed = true
    notice = ""
    let token = UUID()
    recordingID = token
    preparing = Task {
      let authorized = await AVAudioApplication.requestRecordPermission()
      guard token == recordingID, pressed, phase == .active, !Task.isCancelled else { return }
      let file = FileManager.default.temporaryDirectory.appendingPathComponent(
        "madar-voice-" + UUID().uuidString + ".wav")
      do {
        guard authorized else { throw Failure(error: "permission") }
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.record, mode: .measurement)
        try audio.setActive(true)
        let r = try AVAudioRecorder(
          url: file,
          settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
          ])
        r.isMeteringEnabled = true
        guard r.record(forDuration: 16) else { throw Failure(error: "provider") }
        recorder = r
        timer = Task {
          try? await Task.sleep(for: .seconds(15))
          if !Task.isCancelled, token == recordingID { finish(accept: true) }
        }
      } catch {
        try? FileManager.default.removeItem(at: file)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        finish(accept: false)
        center.fail(error)
      }
    }
  }
  @MainActor private func finish(accept: Bool) {
    recordingID = UUID()
    pressed = false
    preparing?.cancel()
    timer?.cancel()
    if !accept { transcription?.cancel() }
    guard let r = recorder else { return }
    recorder = nil
    let url = r.url
    let duration = r.currentTime
    r.stop()
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    guard accept, duration > 0.35, phase == .active else {
      try? FileManager.default.removeItem(at: url)
      return
    }
    transcription = Task {
      defer {
        try? FileManager.default.removeItem(at: url)
        transcription = nil
      }
      do {
        try await center.reserve(model.id)
        defer { center.current = nil }
        let speech = try await model.transcribe(url, arabic: arabic)
        try Task.checkCancellation()
        guard phase == .active else { return }
        text = speech
        notice = tr("Review transcription")
      } catch { center.fail(error) }
    }
  }
}
