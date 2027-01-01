import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum Panel: String, CaseIterable, Identifiable {
  case model, materials, camera, timeline, export
  var id: Self { self }
  var icon: String {
    switch self {
    case .model: return "cube"
    case .materials: return "circle.lefthalf.filled"
    case .camera: return "video"
    case .timeline: return "film"
    case .export: return "square.and.arrow.up"
    }
  }
}

struct Project: Identifiable, Hashable {
  let id: String
  let url: URL
  let modified: Date
  var title: String { url.deletingPathExtension().lastPathComponent }
  var cover: URL { url.deletingPathExtension().appendingPathExtension("madar.png") }
  var previous: URL {
    url.deletingLastPathComponent().appendingPathComponent(
      "." + url.lastPathComponent + ".previous.blend")
  }
  var recovery: URL {
    url.deletingLastPathComponent().appendingPathComponent(
      "." + url.lastPathComponent + ".recovery.blend")
  }
}

func tr(_ key: String) -> String { NSLocalizedString(key, comment: "") }
func feedback(_ event: UINotificationFeedbackGenerator.FeedbackType? = nil) {
  guard !UserDefaults.standard.bool(forKey: "quiet") else { return }
  if let event {
    UINotificationFeedbackGenerator().notificationOccurred(event)
  } else {
    UISelectionFeedbackGenerator().selectionChanged()
  }
}

@MainActor final class SessionModel: ObservableObject {
  @Published var state: Snapshot?
  @Published var projects = [Project]()
  @Published var editing = false
  @Published var panel = Panel.model
  @Published var chatPanel: Panel?
  @Published var error: String?
  weak var models: ModelCenter?
  @Published var importing = false
  @Published var importProgress: Double?
  private var copying: Task<Void, Error>?
  @Published var busy = false
  @Published var delayed = false
  @Published var choices = [String]()
  @Published var share: URL?
  @Published var recovery: Project?
  @Published var playing = false
  @Published var pendingSave = false
  @Published var tags =
    UserDefaults.standard.dictionary(forKey: "projectTags") as? [String: [String]] ?? [:]
  func addTag(_ tag: String, project: String) {
    guard project == state?.file, !project.isEmpty else { return }
    if !(tags[project] ?? []).contains(tag) {
      tags[project, default: []].append(tag)
      UserDefaults.standard.set(tags, forKey: "projectTags")
      feedback(.success)
    }
  }
  @Published var favorites = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])
  let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Madar")
  var directory: URL { base.appendingPathComponent("Projects") }
  private var current: UInt64 = 0
  private var waiting = [(Request, (Result<Snapshot, Error>) -> Void)]()
  private var active = false
  private var booted = false
  var availableForPeer: Bool {
    !active && waiting.isEmpty && !playing && !busy && !importing && !pendingSave
      && panel != .camera && models?.locked != true
  }

  func start() {
    guard !booted else { return }
    booted = true
    mount()
  }
  private func mount() {
    Task {
      let id = UUID().uuidString
      let marker = base.appendingPathComponent(".mount-" + id)
      do {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(id.utf8).write(to: marker, options: .atomic)
        defer { try? FileManager.default.removeItem(at: marker) }
        _ = try await call("inspect", ["mount": base.path, "marker": id])
        refresh()
      } catch {
        delayed = true
        report(Failure(error: "storage"))
      }
    }
  }

  func refresh() {
    let manager = FileManager.default
    let files = manager.enumerator(
      at: directory,
      includingPropertiesForKeys: [
        .contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey,
      ], options: [.skipsHiddenFiles])
    var found = [Project]()
    while let file = files?.nextObject() as? URL {
      guard file.pathExtension.lowercased() == "blend",
        let attrs = try? file.resourceValues(forKeys: [
          .contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey,
        ]),
        attrs.isRegularFile == true, attrs.isSymbolicLink != true
      else { continue }
      guard let id = try? ProjectPath.identifier(file, under: directory),
        (try? ProjectPath.validate(file)) != nil
      else { continue }
      found.append(
        Project(id: id, url: file, modified: attrs.contentModificationDate ?? .distantPast))
    }
    let defaults = UserDefaults.standard
    if let old = defaults.string(forKey: "lastProject"),
      let migrated = ProjectPath.match(old, ids: found.map(\.id)), migrated != old
    {
      defaults.set(migrated, forKey: "lastProject")
    }
    projects = found.sorted { $0.modified > $1.modified }
  }
  func star(_ id: String) {
    if !favorites.insert(id).inserted { favorites.remove(id) }
    UserDefaults.standard.set(Array(favorites), forKey: "favorites")
  }

  private func next() {
    guard !active, !waiting.isEmpty else { return }
    active = true
    let (request, reply) = waiting.removeFirst()
    Task {
      defer {
        current = 0
        active = false
        next()
      }
      do {
        current = try MadarBridge.send(request)
        let start = ProcessInfo.processInfo.systemUptime
        while true {
          if let snapshot = try MadarBridge.read(current) {
            guard snapshot.rev >= (state?.rev ?? 0) else { throw Failure(error: "stale") }
            delayed = false
            state = snapshot
            reply(.success(snapshot))
            return
          }
          if state == nil && !delayed && ProcessInfo.processInfo.systemUptime - start > 12 {
            delayed = true
          }
          try await Task.sleep(for: .milliseconds(delayed ? 100 : 8))
        }
      } catch {
        if state == nil { delayed = true }
        reply(.failure(error))
      }
    }
  }

  func call(_ op: String, _ values: [String: Any] = [:]) async throws -> Snapshot {
    let request = Request(op: op, rev: state?.rev ?? 0, values: values)
    return try await withCheckedThrowingContinuation { continuation in
      waiting.append((request, { continuation.resume(with: $0) }))
      next()
    }
  }

  func report(_ problem: Error) {
    if problem is CancellationError { return }
    let key = (problem as? Failure)?.error ?? "failed"
    if key.lowercased() == "cancelled" { return }
    let text = tr("error." + key)
    error = text == "error." + key ? tr("error.failed") : text
    feedback(.error)
  }
  func send(_ op: String, _ values: [String: Any] = [:]) {
    let request = Request(op: op, rev: state?.rev ?? 0, values: values)
    if let last = waiting.last, last.0.op == op, last.0.rev == request.rev,
      ["change", "pose", "frame", "cameraSlide"].contains(op)
    {
      waiting[waiting.count - 1].0 = request
      return
    }
    waiting.append(
      (
        request,
        { [weak self] result in
          switch result {
          case .failure(let error): self?.report(error)
          case .success:
            if ["pick", "key", "commit", "transform", "select"].contains(op) { feedback() }
          }
        }
      ))
    next()
  }
  func retryStartup() {
    guard state == nil else { return }
    if current != 0 { studio_cancel(current) }
    delayed = false
    mount()
  }
  func cancelImport() {
    if let copying { copying.cancel() } else if current != 0 { studio_cancel(current) }
  }
  func run(_ body: @escaping @MainActor () async throws -> Void) {
    guard !busy else { return }
    playing = false
    busy = true
    Task {
      defer { busy = false }
      do { try await body() } catch { report(error) }
    }
  }
  func load(_ name: String?) async throws {
    let loaded: Snapshot
    if let name {
      let url = directory.appendingPathComponent(name)
      do {
        guard try ProjectPath.identifier(url, under: directory) == name else {
          throw Failure(error: "outside")
        }
        let size = try ProjectPath.validate(url)
        loaded = try await call("open", ["name": name, "size": size])
      } catch let failure as Failure { throw failure } catch { throw Failure(error: "missingFile") }
    } else {
      loaded = try await call("new")
    }
    refresh()
    panel = .model
    editing = true
    if !loaded.file.isEmpty { UserDefaults.standard.set(loaded.file, forKey: "lastProject") }
    feedback()
  }
  func open(_ item: Project) {
    if FileManager.default.fileExists(atPath: item.recovery.path) {
      recovery = item
      return
    }
    run { try await self.load(item.id) }
  }
  func restore(_ item: Project, previous: Bool = false) {
    run {
      let copy = item.url.deletingLastPathComponent().appendingPathComponent(
        item.title + "-" + UUID().uuidString.prefix(6) + ".blend")
      let source = previous ? item.previous : item.recovery
      _ = try ProjectPath.validate(source)
      try FileManager.default.copyItem(at: source, to: copy)
      self.refresh()
      try await self.load(ProjectPath.identifier(copy, under: self.directory))
    }
  }
  func save(exit: Bool = false, name: String? = nil) {
    run { [self] in
      var args = [String: Any]()
      if let name { args["name"] = name + ".blend" }
      let saved = try await self.call("save", args)
      UserDefaults.standard.set(saved.file, forKey: "lastProject")
      if !saved.camera.isEmpty && models?.locked != true {
        models?.rendering = true
        defer { models?.rendering = false }
        do { _ = try await self.call("cover", ["width": 320, "samples": 1]) } catch {
          self.report(error)
        }
      }
      self.refresh()
      feedback(.success)
      if exit { try await self.close() }
    }
  }
  func close() async throws {
    _ = try await call("close", ["discard": true])
    editing = false
    refresh()
  }
  func back() {
    playing = false
    if state?.dirty == true { pendingSave = true } else { run { try await self.close() } }
  }
  func accept(_ url: URL) {
    run {
      let inbox = self.base.appendingPathComponent("Inbox").appendingPathComponent(
        UUID().uuidString)
      let target = inbox.appendingPathComponent(url.lastPathComponent)
      try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: inbox) }
      guard ["zip", "blend"].contains(url.pathExtension.lowercased()) else {
        throw Failure(error: "unsupported")
      }
      self.importing = true
      defer {
        self.importing = false
        self.copying = nil
        self.importProgress = nil
      }
      let copy = Task.detached(priority: .userInitiated) {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var problem: Error?
        NSFileCoordinator().coordinate(
          readingItemAt: url, options: .withoutChanges, error: &coordinationError
        ) { source in
          do {
            let attrs = try source.resourceValues(forKeys: [
              .isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey,
            ])
            guard attrs.isRegularFile == true, attrs.isSymbolicLink != true,
              (attrs.fileSize ?? Int.max) <= 2_147_483_648
            else { throw Failure(error: "limit") }
            try Task.checkCancellation()
            guard let size = attrs.fileSize, size > 0,
              FileManager.default.createFile(atPath: target.path, contents: nil)
            else {
              throw Failure(error: "incomplete")
            }
            let input = try FileHandle(forReadingFrom: source)
            defer { try? input.close() }
            let output = try FileHandle(forWritingTo: target)
            defer { try? output.close() }
            var count = 0
            while let bytes = try input.read(upToCount: 1 << 20), !bytes.isEmpty {
              try Task.checkCancellation()
              count += bytes.count
              guard count <= size else { throw Failure(error: "limit") }
              try output.write(contentsOf: bytes)
              let progress = Double(count) / Double(size)
              Task { @MainActor in if self.copying != nil { self.importProgress = progress } }
            }
            try output.synchronize()
            guard count == size else { throw Failure(error: "incomplete") }
          } catch { problem = error }
        }
        if let e = coordinationError { throw e }
        if let e = problem { throw e }
        try Task.checkCancellation()
      }
      self.copying = copy
      do { try await copy.value } catch is CancellationError { return } catch let failure as Failure
      { throw failure } catch { throw Failure(error: "provider") }
      self.copying = nil
      self.importProgress = nil
      let ids =
        try await self.call(
          "import", ["name": inbox.lastPathComponent + "/" + target.lastPathComponent]
        ).projects ?? []
      if ids.count == 1, url == Bundle.main.url(forResource: "Kora", withExtension: "blend"),
        let cover = Bundle.main.url(forResource: "Kora", withExtension: "png")
      {
        let thumbnail = self.directory.appendingPathComponent(ids[0]).deletingPathExtension()
          .appendingPathExtension("madar.png")
        try? FileManager.default.copyItem(at: cover, to: thumbnail)
      }
      if ids.count == 1 { try await self.load(ids[0]) } else { self.choices = ids }
    }
  }
}

struct ShareSheet: UIViewControllerRepresentable {
  let items: [URL]
  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: items, applicationActivities: nil)
  }
  func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct MadarRoot: View {
  @StateObject private var session = SessionModel()
  @StateObject private var models = ModelCenter()
  @StateObject private var connections = ConnectionCenter()
  @Environment(\.scenePhase) private var phase
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    ZStack {
      Group {
        if session.editing, let scene = session.state {
          Editor(scene: scene).transition(.opacity)
        } else {
          LibraryRoot().background(Color(uiColor: .systemBackground).ignoresSafeArea())
        }
      }.disabled(session.busy || session.state == nil)
        .accessibilityHidden(session.busy || session.state == nil)
      if session.busy || session.state == nil {
        Color.black.opacity(0.22).ignoresSafeArea()
        VStack(spacing: 16) {
          if session.delayed && session.state == nil {
            Image(systemName: "exclamationmark.circle").font(.title)
            Text("Engine not responding").multilineTextAlignment(.center)
            Button("Retry") { session.retryStartup() }.buttonStyle(.borderedProminent)
          } else {
            ProgressView(value: session.importProgress).frame(maxWidth: 180)
            Text(session.state == nil ? tr("Starting engine") : tr("Working"))
          }
          if session.importing { Button("Cancel") { session.cancelImport() } }
        }.padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26))
          .accessibilityIdentifier("madar.progress")
      }
    }
    .sheet(isPresented: $models.showing, onDismiss: { models.studio = false; models.chatOpen = false }) {
      IntelligenceView().environmentObject(models).environmentObject(session)
        .environmentObject(connections).modifier(ConsentBanner(manager: connections))
        .presentationDetents(models.chatOpen ? [.large] : [.medium, .large]).presentationDragIndicator(.visible)
    }
    .environmentObject(models)
    .environmentObject(session)
    .environmentObject(connections)
    .modifier(ConsentBanner(manager: connections, presented: !models.showing))
    .onChange(of: session.state?.rev) { _, _ in
      models.chat.stop()
      models.chat.clear()
      models.reset()
      connections.stop()
    }
    .onChange(of: session.editing) { _, editing in if !editing { connections.stop(); models.chat.stop(); models.chat.clear() } }
    .onReceive(
      NotificationCenter.default.publisher(
        for: UIApplication.protectedDataWillBecomeUnavailableNotification)
    ) { _ in connections.stop() }
    .onReceive(
      NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
    ) { _ in models.trim() }
    .animation(reduced ? nil : .easeOut(duration: 0.2), value: session.editing)
    .task {
      session.models = models
      connections.session = session
      session.start()
    }
    .task(id: session.editing) {
      while session.editing && !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(90)) } catch { break }
        if session.state?.dirty == true && !session.busy && session.panel != .camera {
          session.send("saveRecovery")
        }
      }
    }
    .onChange(of: phase) { _, newValue in
      if newValue == .background {
        models.pause()
        models.trim()
      }
      if newValue != .active {
        connections.stop()
        session.playing = false
        if session.editing && session.state?.dirty == true && !session.busy
          && session.panel != .camera
        {
          session.send("saveRecovery")
        }
      }
    }
    .alert(
      "Madar",
      isPresented: Binding(get: { session.error != nil }, set: { if !$0 { session.error = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(session.error ?? "")
    }
    .confirmationDialog(
      "Save before leaving?", isPresented: $session.pendingSave, titleVisibility: .visible
    ) {
      Button("Save") { session.save(exit: true) }
      Button("Discard changes", role: .destructive) { session.run { try await session.close() } }
      Button("Cancel", role: .cancel) {}
    }
    .confirmationDialog(
      "Restore a local copy?",
      isPresented: Binding(
        get: { session.recovery != nil }, set: { if !$0 { session.recovery = nil } }),
      presenting: session.recovery
    ) { item in
      Button("Recover") { session.restore(item) }
      Button("Open saved") { session.run { try await session.load(item.id) } }
    }
    .confirmationDialog(
      "Choose project",
      isPresented: Binding(
        get: { !session.choices.isEmpty }, set: { if !$0 { session.choices = [] } })
    ) {
      ForEach(session.choices, id: \.self) { id in
        Button(String(id.split(separator: "/").dropFirst().joined(separator: "/"))) {
          session.run { try await session.load(id) }
        }
      }
    }
    .sheet(
      isPresented: Binding(get: { session.share != nil }, set: { if !$0 { session.share = nil } })
    ) {
      if let file = session.share { ShareSheet(items: [file]) }
    }
  }
}

// Called once for the primary GHOST MTKView. UIKit never owns Blender's draw loop.
@_cdecl("MadarAttach")
public func madarAttach(_ raw: UnsafeMutableRawPointer) {
  MainActor.assumeIsolated {
    let owner = Unmanaged<UIViewController>.fromOpaque(raw).takeUnretainedValue()
    guard owner.children.isEmpty else { return }
    let child = UIHostingController(rootView: MadarRoot())
    owner.addChild(child)
    child.view.frame = owner.view.bounds
    child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    child.view.backgroundColor = .clear
    owner.view.addSubview(child.view)
    child.didMove(toParent: owner)
  }
}
