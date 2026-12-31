import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct SceneTarget: Equatable {
  let rev, mutation, frame: Int
  let object, document: String
  let uid: Int64
  init(_ scene: Snapshot) {
    rev = scene.rev
    mutation = scene.mutation
    frame = scene.frame
    object = scene.active
    document = scene.file
    uid = scene.activeID ?? -1
  }
  var fields: [String: Any] {
    ["target": object, "uid": uid, "mutation": mutation, "document": document, "frame": frame]
  }
}

@MainActor final class ModelCenter: ObservableObject {
  let disk = ModelStorage.shared
  let library = CatalogModel.catalog
  private let engine = Inference()
  @Published var records = [String: [Installation]]()
  @Published var downloads = Set<String>()
  @Published var current: String?
  @Published var status = ""
  @Published var bytes = 0
  @Published var speed = 0.0
  @Published var message: String?
  @Published var rendering = false
  @Published var policy =
    ComputeChoice(rawValue: UserDefaults.standard.string(forKey: "modelPolicy") ?? "") ?? .automatic
  {
    didSet { UserDefaults.standard.set(policy.rawValue, forKey: "modelPolicy") }
  }
  @Published var wifi = UserDefaults.standard.object(forKey: "modelWiFi") as? Bool ?? true {
    didSet { UserDefaults.standard.set(wifi, forKey: "modelWiFi") }
  }
  @Published var reports = [String: ModelReport]()
  @Published var reference: CGImage?
  @Published var selected: String?
  @Published var target: SceneTarget?
  @Published var outcome: LocalPrediction?
  @Published var showing = false
  let chat = MadarChat()
  @Published var chatOpen = false
  @Published var studio = false
  @Published var matches = [MatchResult]()
  private var task: URLSessionDownloadTask?
  @Published private var work: Task<Void, Never>?
  private var generation = UUID()
  private var paused = false
  var locked: Bool { current != nil || rendering }
  var computing: Bool { work != nil }
  init() {
    do {
      try disk.setup()
      disk.clean(library)
      for e in library {
        records[e.id] = disk.versions(e)
        if FileManager.default.fileExists(atPath: disk.file(e.key + ".pending").path) {
          downloads.insert(e.id)
        }
        if let data = try? Data(contentsOf: disk.file(e.key + ".report")),
          let report = try? JSONDecoder().decode(ModelReport.self, from: data)
        {
          reports[e.id] = report
        }
      }
    } catch { message = tr("error.storage") }
  }
  func reset() {
    outcome = nil
    matches = []
    reference = nil
    target = nil
    selected = nil
  }
  func start(_ scene: Snapshot?, photo: CGImage? = nil) {
    if scene.map(SceneTarget.init) != target || photo != nil { reset() }
    if let photo {
      reference = photo
      target = scene.map(SceneTarget.init)
    }
    showing = true
  }
  func fail(_ error: Error) {
    guard !(error is CancellationError) else { return }
    let code = (error as? Failure)?.error ?? "model"
    message = tr("error." + code)
  }
  func transfer(_ e: CatalogModel) {
    guard !locked else { return }
    guard disk.hasSpace(e) else {
      message = tr("error.space")
      return
    }
    let nonce = UUID()
    generation = nonce
    let output = disk.file(nonce.uuidString + ".transfer")
    let pending = disk.file(e.key + ".pending")
    let resume = disk.file(e.key + ".resume")
    do { try Data(e.key.utf8).write(to: pending, options: .atomic) } catch {
      fail(error)
      return
    }
    downloads.insert(e.id)
    current = e.id
    paused = false
    status = "Downloading"
    bytes = 0
    speed = 0
    let client = ModelTransfer(
      e, file: output,
      progress: { [weak self] n, s in
        Task { @MainActor in
          guard let self, self.generation == nonce, self.task != nil else { return }
          self.bytes = n
          self.speed = s
        }
      },
      finish: { [weak self] ok, data in
        Task { @MainActor in
          guard let self, self.generation == nonce else {
            try? FileManager.default.removeItem(at: output)
            return
          }
          self.task = nil
          self.current = nil
          if let data { try? data.write(to: resume, options: .atomic) }
          if !ok {
            if data == nil && !self.paused { try? FileManager.default.removeItem(at: resume) }
            if !self.paused { self.message = tr("error.download") }
            return
          }
          try? FileManager.default.removeItem(at: resume)
          if self.rendering {
            try? FileManager.default.removeItem(at: output)
            self.message = tr("error.busy")
            return
          }
          self.install(e, file: output, local: false)
        }
      })
    let config = URLSessionConfiguration.ephemeral
    config.allowsCellularAccess = !wifi
    config.allowsExpensiveNetworkAccess = !wifi
    config.httpShouldSetCookies = false
    config.urlCredentialStorage = nil
    config.urlCache = nil
    let session = URLSession(configuration: config, delegate: client, delegateQueue: nil)
    if let data = try? Data(contentsOf: resume), !data.isEmpty {
      task = session.downloadTask(withResumeData: data)
    } else {
      task = session.downloadTask(with: e.sourceURL)
    }
    if let original = task?.originalRequest?.url, original != e.sourceURL {
      task?.cancel()
      try? FileManager.default.removeItem(at: resume)
      generation = UUID()
      current = nil
      task = nil
      message = tr("error.download")
      return
    }
    task?.resume()
  }
  func pause() {
    guard let task, let transferID = current, !paused else { return }
    paused = true
    status = "Pausing"
    // Completion error carries URLSession's opaque resume data on supported servers.
    task.cancel(byProducingResumeData: { [weak self, generation] data in
      Task { @MainActor in
        guard let self, self.generation == generation, self.paused, let data,
          let entry = self.library.first(where: { $0.id == transferID })
        else { return }
        try? data.write(to: self.disk.file(entry.key + ".resume"), options: .atomic)
      }
    })
  }
  func cancel(_ e: CatalogModel) {
    if current == e.id {
      if let work {
        work.cancel()
        return
      }
      generation = UUID()
      task?.cancel()
      task = nil
      current = nil
    }
    clearPending(e)
  }
  func clearPending(_ e: CatalogModel) {
    downloads.remove(e.id)
    for ext in [".resume", ".pending"] {
      try? FileManager.default.removeItem(at: disk.file(e.key + ext))
    }
  }
  func install(_ e: CatalogModel, file: URL, local: Bool) {
    guard !locked else { return }
    current = e.id
    status = "Verifying and testing"
    work = Task {
      defer {
        if !local { try? FileManager.default.removeItem(at: file) }
        work = nil
        current = nil
      }
      do {
        _ = try await engine.install(e, input: file, local: local, policy: policy)
        clearPending(e)
        records[e.id] = disk.versions(e)
        feedback(.success)
      } catch is CancellationError { clearPending(e) } catch { fail(error) }
    }
  }
  func change(_ e: CatalogModel, rollback: Bool) {
    guard !locked else { return }
    current = e.id
    status = "Working"
    work = Task {
      defer {
        work = nil
        current = nil
      }
      await engine.release()
      do {
        let old = disk.versions(e)
        if rollback && old.count < 2 { throw Failure(error: "model") }
        try disk.activate(rollback ? Array(old.reversed()) : [], model: e)
        records[e.id] = disk.versions(e)
        outcome = nil
        if !rollback {
          if e.task == "search" { clearIndex(e) }
          clearPending(e)
          for setting in ComputeChoice.allCases {
            try? FileManager.default.removeItem(at: profile(e, setting: setting))
          }
          try? FileManager.default.removeItem(at: disk.file(e.key + ".report"))
          reports[e.id] = nil
        }
      } catch { fail(error) }
    }
  }
  func pick(_ url: URL, session: SessionModel) {
    guard !locked else { return }
    let mark = session.state.map(SceneTarget.init)
    generation = UUID()
    let token = generation
    outcome = nil
    matches = []
    reference = nil
    Task {
      do {
        let photo = try await Task.detached { try Inference.photo(url) }.value
        guard generation == token, session.state.map(SceneTarget.init) == mark else { return }
        reference = photo
        target = mark
      } catch { fail(error) }
    }
  }
  func clearIndex(_ e: CatalogModel) {
    matches = []
    let url = disk.file(e.id + ".vectors")
    if FileManager.default.fileExists(atPath: url.path) {
      do { try FileManager.default.removeItem(at: url) } catch { fail(error) }
    }
  }
  func search(_ e: CatalogModel, files: [URL]) {
    guard !locked, let image = reference else { return }
    current = e.id
    matches = []
    status = "Processing"
    let token = generation
    work = Task {
      defer {
        current = nil
        work = nil
      }
      do {
        let ranked = try await engine.similar(e, photo: image, files: files, policy: effective(e))
        try Task.checkCancellation()
        if token == generation, reference === image { matches = ranked }
      } catch { fail(error) }
    }
  }
  private func profile(_ entry: CatalogModel, setting: ComputeChoice) -> URL {
    disk.file(
      entry.key + "-" + String(ComputeChoice.allCases.firstIndex(of: setting) ?? 0) + ".profile")
  }
  func effective(_ entry: CatalogModel) -> ComputeChoice {
    guard policy == .automatic else { return policy }
    let results = ComputeChoice.allCases.compactMap { setting -> ModelReport? in
      guard let data = try? Data(contentsOf: profile(entry, setting: setting)),
        let report = try? JSONDecoder().decode(ModelReport.self, from: data),
        report.qualifies(for: entry)
      else { return nil }
      return report
    }
    guard results.count > 1, let best = results.min(by: { $0.p95MS < $1.p95MS }) else {
      return .automatic
    }
    return ComputeChoice(rawValue: best.requested) ?? .automatic
  }
  func predict(_ entry: CatalogModel, session: SessionModel, benchmark: Bool = false) {
    guard !locked, let photo = reference, let captured = target,
      captured == session.state.map(SceneTarget.init)
    else {
      message = tr("error.stale")
      return
    }
    current = entry.id
    selected = entry.id
    outcome = nil
    status = benchmark ? "Measuring" : "Processing"
    work = Task {
      defer {
        current = nil
        work = nil
      }
      do {
        let setting = benchmark ? policy : effective(entry)
        let (result, report) = try await engine.run(
          entry, photo: photo, policy: setting, benchmark: benchmark)
        try Task.checkCancellation()
        guard session.state.map(SceneTarget.init) == captured, target == captured,
          selected == entry.id
        else { throw Failure(error: "stale") }
        outcome = result
        if let report {
          let data = try JSONEncoder().encode(report)
          try data.write(to: disk.file(entry.key + ".report"), options: .atomic)
          try data.write(to: profile(entry, setting: setting), options: .atomic)
          reports[entry.id] = report
        }
        feedback(.success)
      } catch { fail(error) }
    }
  }
  func apply(_ entry: CatalogModel, data: Data, session: SessionModel, settings: [String: Any]) {
    guard !locked, let mark = target, mark == session.state.map(SceneTarget.init),
      selected == entry.id, session.editing
    else {
      message = tr("error.stale")
      return
    }
    current = entry.id
    status = "Applying"
    work = Task {
      defer {
        current = nil
        work = nil
      }
      let id = UUID().uuidString
      let inbox = session.base.appendingPathComponent("Inbox")
      let path = inbox.appendingPathComponent(id + ".png")
      do {
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        try data.write(to: path, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: path) }
        var args = mark.fields
        args["name"] = id + ".png"
        args["model"] = entry.id
        args["version"] = entry.version
        args["settings"] = settings
        args["kind"] = entry.task
        _ = try await session.call("dataMap", args)
        reset()
        showing = false
        feedback(.success)
      } catch { fail(error) }
    }
  }
  func reserve(_ id: String) async throws {
    guard !locked else { throw Failure(error: "busy") }
    current = id
    status = "Processing"
    await engine.release()
    if Task.isCancelled {
      current = nil
      throw CancellationError()
    }
  }
  func trim() { if work == nil { Task { await engine.release() } } }
}
