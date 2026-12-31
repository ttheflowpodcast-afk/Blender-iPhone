import SwiftUI
import UniformTypeIdentifiers

extension CatalogModel {
  var title: String {
    tr(
      task == "search"
        ? "Find similar textures"
        : task == "depth" ? "Depth map" : task == "mask" ? "Class mask" : "Suggest tags")
  }
  var symbol: String {
    task == "search"
      ? "photo.stack"
      : task == "depth" ? "square.3.layers.3d" : task == "mask" ? "person.crop.square" : "tag"
  }
  var example: String {
    tr(
      task == "search"
        ? "Visual similarity · selected images only"
        : task == "depth"
          ? "Relative depth, not metres"
          : task == "mask" ? "Mask one of 21 classes" : "Five suggested labels")
  }
}
private func spaceLabel(_ bytes: Int) -> String {
  ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
}

struct StudioButton: View {
  @EnvironmentObject var center: ModelCenter
  @EnvironmentObject var session: SessionModel
  var photo: CGImage? = nil
  var body: some View {
    Button("ComfyUI", systemImage: "point.3.connected.trianglepath.dotted") {
      center.start(session.state, photo: photo)
      center.studio = true
    }
  }
}
struct ChatButton: View {
  @EnvironmentObject var center: ModelCenter
  @EnvironmentObject var session: SessionModel
  var body: some View {
    Button("ChatGPT", systemImage: "bubble.left.and.bubble.right") {
      center.start(session.state)
      center.chatOpen = true
    }
  }
}
struct IntelligenceButton: View {
  @EnvironmentObject var center: ModelCenter
  @EnvironmentObject var session: SessionModel
  var body: some View {
    Button("Intelligence tools", systemImage: "sparkles") { center.start(session.state) }
      .accessibilityIdentifier("madar.intelligence")
  }
}

struct IntelligenceView: View {
  @EnvironmentObject var center: ModelCenter
  @EnvironmentObject var session: SessionModel
  @Environment(\.dismiss) private var dismiss
  @State private var search = ""
  @State private var filter = 0
  @State private var fits = false
  @State private var choose = false
  var body: some View {
    NavigationStack {
      List {
        Section {
          NavigationLink {
            MadarChatView(room:center.chat)
          } label: {
            Label("ChatGPT",systemImage:"bubble.left.and.bubble.right")
          }
          NavigationLink {
            PairingView()
          } label: {
            Label("Connections", systemImage: "network")
          }
          if session.editing {
            NavigationLink {
              WorkflowStudio()
            } label: {
              Label("ComfyUI", systemImage: "point.3.connected.trianglepath.dotted")
            }
          }
        }
        Section {
          Button("Choose reference image", systemImage: "photo") { choose = true }
            .disabled(center.locked)
          if let photo = center.reference {
            Image(decorative: photo, scale: 1).resizable().scaledToFit()
              .frame(maxWidth: .infinity, minHeight: 72, maxHeight: 154)
          }
          if session.editing, let state = session.state {
            Text(state.title + " · " + state.active).font(.footnote).foregroundStyle(.secondary)
          }
        }
        if session.editing, let scene = session.state, scene.mode == "OBJECT", !scene.active.isEmpty
        {
          NavigationLink {
            PlanAssistant()
          } label: {
            Label("Local assistant", systemImage: "text.bubble")
          }
        }
        Section {
          Picker("Collection", selection: $filter) {
            Text("Explore").tag(0)
            Text("Installed").tag(1)
            Text("Downloads").tag(2)
          }.pickerStyle(.menu)
          Toggle("Fits this device", isOn: $fits)
          let matches = center.library.filter { e in
            (filter == 0 || (filter == 1 && center.records[e.id]?.first != nil)
              || (filter == 2 && center.downloads.contains(e.id)))
              && (!fits || (center.records[e.id]?.first != nil || center.disk.hasSpace(e)))
              && (search.isEmpty || (e.title + e.id).localizedCaseInsensitiveContains(search))
          }
          if matches.isEmpty { Text("No matching models").foregroundStyle(.secondary) }
          ForEach(matches) { entry in
            NavigationLink {
              ModelDetail(entry: entry)
            } label: {
              HStack(alignment: .top, spacing: 14) {
                Image(systemName: entry.symbol).font(.title2).foregroundStyle(.tint).frame(
                  width: 32)
                VStack(alignment: .leading, spacing: 5) {
                  Text(entry.title).font(.headline)
                  Text(entry.id).font(.subheadline).foregroundStyle(.secondary)
                  if center.current == entry.id {
                    Text(tr(center.status))
                    if center.status == "Downloading" {
                      ProgressView(value: Double(center.bytes), total: Double(entry.byteCount))
                    }
                  } else if let item = center.records[entry.id]?.first {
                    Label(
                      tr("Installed") + " · " + spaceLabel(item.bytes),
                      systemImage: "checkmark.circle")
                  } else {
                    Text(spaceLabel(entry.byteCount)).font(.caption)
                  }
                }
              }.padding(.vertical, 4)
            }
          }
        }
        Section("Optional models") {
          ForEach(
            RuntimeModel.all.filter { item in
              (filter == 0 || (filter == 1 && item.ready))
                && (search.isEmpty || item.title.localizedCaseInsensitiveContains(search))
            }
          ) { item in
            NavigationLink {
              RuntimeDetail(item: item)
            } label: {
              Label(
                item.title,
                systemImage: item.id == "whisper"
                  ? "mic" : item.id == "x2" ? "viewfinder" : "bubble.left")
            }
          }
        }
        Section {
          Toggle("Wi-Fi only", isOn: $center.wifi)
          Picker("Requested compute", selection: $center.policy) {
            ForEach(ComputeChoice.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
          }
          LabeledContent("Available", value: Inference.devices)
        } footer: {
          Text("Images stay here. Download only on request. Apple chooses the actual processor.")
        }.disabled(center.locked)
      }.navigationTitle("Intelligence")
        .navigationDestination(isPresented: $center.chatOpen) { MadarChatView(room:center.chat) }
        .navigationDestination(isPresented: $center.studio) { WorkflowStudio() }
        .onDisappear { if !center.showing { center.studio = false } }
        .searchable(text: $search, prompt: "Find models")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Close") { dismiss() } } }
        .fileImporter(isPresented: $choose, allowedContentTypes: [.image]) { result in
          if case .success(let url) = result { center.pick(url, session: session) }
        }
    }
    .alert(
      "Madar",
      isPresented: Binding(get: { center.message != nil }, set: { if !$0 { center.message = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(center.message ?? "")
    }
  }
}

struct ModelDetail: View {
  @EnvironmentObject var center: ModelCenter
  @EnvironmentObject var session: SessionModel
  let entry: CatalogModel
  @State private var importing = false
  @State private var picking = false
  @State private var candidates = false
  @State private var confirm = false
  @State private var deleting = false
  @State private var category = 0
  @State private var invert = false
  @State private var feather = false
  @State private var low = 0.0
  @State private var high = 1.0
  @State private var original = false
  @State private var png: Data?
  private var installed: Installation? { center.records[entry.id]?.first }
  private var prediction: LocalPrediction? { center.selected == entry.id ? center.outcome : nil }
  private var resultKey: String {
    "\(prediction?.elapsed ?? 0)-\(invert)-\(category)-\(feather)-\(low)-\(high)"
  }
  var body: some View {
    Form {
      Section {
        Text(entry.id).font(.headline)
        Text(entry.example)
        Text(entry.sourceURL.host ?? "Apple").font(.caption).foregroundStyle(.secondary)
        LabeledContent("Version", value: entry.version)
        Link(
          "Apple · Core ML",
          destination:
            URL(string: "https://developer.apple.com/machine-learning/models/")!)
        Link(entry.license, destination: entry.licenseURL)
        LabeledContent("Transfer", value: spaceLabel(entry.byteCount))
        LabeledContent("Source on disk", value: spaceLabel(entry.unpacked))
        LabeledContent("Space budget", value: spaceLabel(entry.budget))
        LabeledContent("System", value: "iOS 26+ · Core ML")
        LabeledContent("Input", value: entry.input)
        LabeledContent("Output", value: entry.output)
        DisclosureGroup("SHA-256") {
          Text(entry.sha256).font(.caption.monospaced()).textSelection(.enabled)
        }
      }
      actions
      if let item = installed {
        Section {
          LabeledContent("On disk", value: spaceLabel(item.bytes))
          LabeledContent("Origin", value: tr(item.local ? "Files" : "Apple download"))
          LabeledContent("Tested", value: item.tested.formatted())
          if item.system != Inference.system { Text("System changed. Retest or rebuild.") }
          if center.reference != nil {
            Button(entry.title, systemImage: entry.symbol) {
              if entry.task == "search" {
                candidates = true
              } else {
                center.predict(entry, session: session)
              }
            }
            .disabled(center.locked).accessibilityIdentifier("madar.runModel")
          }
          Button("Choose reference image", systemImage: "photo") { picking = true }.disabled(
            center.locked)
        }
        if entry.task == "search" {
          Section("Cosine similarity") {
            ForEach(center.matches) { item in
              LabeledContent(
                item.name, value: item.score.formatted(.number.precision(.fractionLength(3))))
            }
            Button("Clear image index", role: .destructive) { center.clearIndex(entry) }.disabled(
              center.locked)
          }
        } else if let prediction {
          results(prediction)
        }
        diagnostics
        Section {
          Button("Recompile offline") {
            center.install(
              entry, file: center.disk.file(item.folder + "/" + entry.localName), local: true)
          }.disabled(center.locked || entry.key != item.key)
          if (center.records[entry.id]?.count ?? 0) > 1 {
            Button("Roll back") { center.change(entry, rollback: true) }.disabled(center.locked)
          }
          Button("Delete model", role: .destructive) { deleting = true }.disabled(center.locked)
        }
      }
    }
    .navigationTitle(entry.title).navigationBarTitleDisplayMode(.inline)
    .fileImporter(
      isPresented: $candidates, allowedContentTypes: [.image], allowsMultipleSelection: true
    ) { result in
      if case .success(let files) = result { center.search(entry, files: files) }
    }
    .fileImporter(isPresented: $picking, allowedContentTypes: [.image]) { result in
      if case .success(let url) = result { center.pick(url, session: session) }
    }
    .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .package, .folder]) {
      result in
      if case .success(let file) = result { center.install(entry, file: file, local: true) }
    }
    .confirmationDialog("Download this model?", isPresented: $confirm, titleVisibility: .visible) {
      Button(tr("Download") + " · " + spaceLabel(entry.byteCount)) { center.transfer(entry) }
    } message: {
      Text(entry.sourceURL.absoluteString + "\n" + entry.license)
    }
    .confirmationDialog(
      "Delete installed copies?", isPresented: $deleting, titleVisibility: .visible
    ) {
      Button("Delete model", role: .destructive) { center.change(entry, rollback: false) }
    } message: {
      Text(
        spaceLabel((center.records[entry.id] ?? []).reduce(0) { $0 + $1.bytes }) + " · "
          + tr("Project maps and original files stay intact."))
    }
    .task(id: resultKey) {
      png = nil
      guard entry.task != "search", let prediction, prediction.tags.isEmpty else { return }
      if !prediction.classes.isEmpty && !prediction.classes.contains(category) {
        category = prediction.classes.first ?? 0
        return
      }
      let (flip, minVal, maxVal, cls, soft) = (invert, low, high, category, feather)
      do {
        try await Task.sleep(for: .milliseconds(40))
        let data = try await Task.detached {
          try prediction.png(invert: flip, low: minVal, high: maxVal, category: cls, feather: soft)
        }.value
        try Task.checkCancellation()
        png = data
      } catch { center.fail(error) }
    }
  }
  @ViewBuilder private var actions: some View {
    Section {
      if center.current == entry.id {
        Text(tr(center.status))
        if center.status == "Downloading" || center.status == "Pausing" {
          ProgressView(value: Double(center.bytes), total: Double(entry.byteCount))
          Text(
            spaceLabel(center.bytes) + " / " + spaceLabel(entry.byteCount) + " · "
              + spaceLabel(Int(center.speed)) + "/s"
          )
          .font(.footnote.monospacedDigit())
          Button("Pause") { center.pause() }
        }
        if center.status != "Applying" {
          Button("Cancel", role: .destructive) { center.cancel(entry) }
        }
      } else {
        if installed?.key != entry.key || center.downloads.contains(entry.id) {
          Button(
            center.downloads.contains(entry.id) ? tr("Resume or retry") : tr("Download"),
            systemImage: "arrow.down.circle"
          ) { confirm = true }
          .disabled(center.locked || !center.disk.hasSpace(entry))
          if !center.disk.hasSpace(entry) { Text(tr("error.space")) }
          if center.downloads.contains(entry.id) {
            Button("Cancel", role: .destructive) { center.cancel(entry) }
          }
        }
        Button("Import verified model", systemImage: "folder") { importing = true }.disabled(
          center.locked)
      }
    } footer: {
      Text(
        "Only the listed file or its exact package is accepted. Keep Madar open during transfer.")
    }
  }
  @ViewBuilder private func results(_ prediction: LocalPrediction) -> some View {
    Section("Compare") {
      Text(String(format: "%.1f ms", prediction.elapsed)).monospacedDigit()
      if prediction.tags.isEmpty {
        Picker("Compare", selection: $original) {
          Text("Original").tag(true)
          Text("Result").tag(false)
        }.pickerStyle(.segmented)
        if original, let photo = center.reference {
          Image(decorative: photo, scale: 1).resizable().scaledToFit()
        } else if let png, let image = UIImage(data: png) {
          Image(uiImage: image).resizable().scaledToFit().accessibilityLabel(entry.title)
        }
        if entry.task == "mask" {
          Picker("Class", selection: $category) {
            ForEach(prediction.classes, id: \.self) { i in Text(entry.labels[i]).tag(i) }
          }
          Toggle("Soften edges", isOn: $feather)
        } else {
          Text("Black point")
          Slider(value: $low, in: 0...0.49).accessibilityLabel("Black point")
          Text("White point")
          Slider(value: $high, in: 0.51...1).accessibilityLabel("White point")
        }
        Toggle("Invert", isOn: $invert)
        if session.editing && session.state?.kind == "MESH", let png {
          Button("Add to material copy", systemImage: "square.stack.3d.up") {
            center.apply(
              entry, data: png, session: session,
              settings: [
                "min": low, "max": high, "invert": invert, "class": category, "feather": feather,
              ])
          }.disabled(center.locked || center.target != session.state.map(SceneTarget.init))
        } else {
          Text("Select a mesh")
        }
      } else {
        ForEach(prediction.tags, id: \.self) { tag in
          Button(tag) {
            if let id = center.target?.document, !id.isEmpty { session.addTag(tag, project: id) }
          }.disabled(!session.editing)
        }
        Text("Tap a suggestion to index this project locally.")
      }
      Button("Discard") { center.outcome = nil }
    }
  }
  @ViewBuilder private var diagnostics: some View {
    Section("Performance") {
      LabeledContent("Requested compute", value: tr(center.policy.rawValue))
      LabeledContent("Model configuration", value: tr(center.effective(entry).rawValue))
      Button("Benchmark against CPU") { center.predict(entry, session: session, benchmark: true) }
        .disabled(center.locked || center.reference == nil)
      if let r = center.reports[entry.id] {
        LabeledContent("Last test", value: r.date.formatted())
        LabeledContent("Test setting", value: tr(r.requested))
        LabeledContent("Preferred operations", value: tr(r.plan))
        LabeledContent("Measured hardware", value: tr(r.measured))
        LabeledContent("Load", value: String(format: "%.1f ms", r.loadMS))
        LabeledContent("Median / p95", value: String(format: "%.1f / %.1f ms", r.medianMS, r.p95MS))
        LabeledContent("Process peak", value: spaceLabel(r.peakBytes))
        LabeledContent("CPU difference", value: String(format: "%.5f", r.cpuDifference))
        if let data = try? JSONEncoder().encode(r) {
          ShareLink(item: String(decoding: data, as: UTF8.self)) {
            Label("Share report", systemImage: "square.and.arrow.up")
          }
        }
      }
    }
  }
}
