import SafariServices
import SwiftUI

@MainActor final class MadarChat: ObservableObject {
  struct Turn: Identifiable {
    let id = UUID()
    let user: Bool
    let text: String
    var actions = [[String: Any]]()
    var target: SceneTarget?
    var done: Int?
    var backup, note: String?
    var file: URL?
    var fields: [String: Any] {
      var values = target?.fields ?? [:]
      values["actions"] = actions
      return values
    }
    var deleting: Bool { actions.first?["action"] as? String == "delete" }
    var canAutoApply: Bool {
      let safe: Set<String> = [
        "object_create", "primitive", "transform", "material_set", "light_add", "light_set",
        "camera_move", "roughness", "lens", "light_color", "light_power", "smooth",
        "aspect", "exposure", "view", "focus", "frame_set",
      ]
      return !actions.isEmpty && actions.allSatisfy { safe.contains($0["action"] as? String ?? "") }
    }
    var details: [String] {
      actions.map { item in
        let name = item["action"] as? String ?? ""
        let args = item.keys.sorted().filter { $0 != "action" }.map { key in
          let value = item[key]!
          let data = try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed)
          return key + "=" + String(decoding: data ?? Data(), as: UTF8.self)
        }
        return tr("edit." + name) + "  " + args.joined(separator: " · ")
      }
    }
  }
  struct Receipt: Decodable {
    let done: Int
    let backup, saved, failure, panel: String?
  }
  @Published var editing = true
  @Published var automatic = false
  @Published var applying = false
  @Published var filming = false
  @Published var localError: String?
  @Published var lastUsage: Int?
  @Published var totalUsage: Int?
  @Published var paused = false
  func resetUsage() {
    paused = false
    lastUsage = nil
    totalUsage = nil
  }
  @Published var login = ChatLogin.load()
  @Published var choices = [ChatLogin.Model]()
  @Published var model = ""
  @Published var turns = [Turn]()
  @Published var draft = ""
  @Published var live = ""
  @Published var issue: ChatIssue?
  @Published var working = false
  @Published var sharing = false
  @Published var volatile = false
  private var job: Task<Void, Never>?
  private var generation = UUID()
  func clear() {
    automatic = false
    localError = nil
    turns = []
    draft = ""
    live = ""
    sharing = false
  }
  func stop() {
    if applying {
      if filming { job?.cancel() }
      return
    }
    generation = UUID()
    job?.cancel()
    job = nil
    working = false
    live = ""
  }
  func run(_ work: @escaping @MainActor () async throws -> Void) {
    guard !working else { return }
    issue = nil
    localError = nil
    working = true
    let id = UUID()
    generation = id
    job = Task {
      defer {
        if id == generation {
          live = ""
          working = false
          job = nil
        }
      }
      do { try await work() } catch {
        if id == generation && !Task.isCancelled {
          if let problem = error as? Failure {
            localError =
              problem.error == "invalid"
              ? tr("Invalid command parameters. Try one edit at a time.")
              : tr("error." + problem.error)
          } else {
            issue = (error as? ChatIssue) ?? .network
          }
          if issue == .limit { paused = true }
        }
      }
    }
  }
  private func retain(_ value: ChatLogin) {
    volatile = !value.save()
    if volatile { ChatLogin.erase() }
    login = value
  }
  func connect(_ existing: Bool) {
    run { [self] in
      let next = try await ChatLogin.connect(previous: existing ? login : nil)
      try Task.checkCancellation()
      clear()
      resetUsage()
      retain(next)
      choices = []
      model = ""
      feedback(.success)
      try await loadModels()
    }
  }
  private func account() async throws -> ChatLogin {
    guard var current = login else { throw ChatIssue.session }
    if current.expiry.timeIntervalSinceNow < 90 {
      current = try await current.renewed()
      try Task.checkCancellation()
      retain(current)
    }
    return current
  }
  func loadModels() async throws {
    let current = try await account()
    let options = try await current.catalog()
    try Task.checkCancellation()
    choices = options
    model = options.first?.id ?? ""
  }
  func disconnect() {
    guard let old = login else { return }
    clear()
    resetUsage()
    var signedOut = old
    signedOut.token = ""
    signedOut.refresh = ""
    signedOut.expiry = .distantPast
    retain(signedOut)
    choices = []
    model = ""
    run { if !(await old.revoke()) { throw ChatIssue.revoke } }
  }
  func send(_ session: SessionModel, _ center: ModelCenter) {
    let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !working, !paused, !prompt.isEmpty, prompt.count <= 4000, !model.isEmpty else { return }
    let edit = editing && session.editing
    let share = sharing && session.editing
    let history = turns.suffix(12).map { turn in
      let status =
        turn.done.map { " [Blender completed \($0)/\(turn.actions.count)]" }
        ?? (turn.actions.isEmpty ? "" : " [Not applied]")
      return [
        "role": turn.user ? "user" : "assistant",
        "content": String(turn.text.prefix(5000)) + status,
      ]
    }
    draft = ""
    let request = Turn(user: true, text: prompt)
    turns.append(request)
    run { [self] in
      do {
        var info = "Not shared"
        var schema: [String: Any]?
        var stamp: SceneTarget?
        if edit || share {
          guard !center.locked, !session.playing, !session.busy else {
            throw Failure(error: "busy")
          }
          let scene = try await session.call("chatTools", ["share": share])
          guard let data = scene.rpc?.data(using: .utf8),
            let tools = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let params = tools["parameters"] as? [String: Any]
          else { throw ChatIssue.invalidEdit }
          if edit {
            schema = params
            stamp = SceneTarget(scene)
          }
          if share {
            let context: [String: Any] = [
              "active": scene.active, "type": scene.kind, "mode": scene.mode,
              "frame": scene.frame, "first": scene.first, "last": scene.last, "fps": scene.fps,
              "lens": scene.lens,
              "width": scene.width, "height": scene.height, "position": scene.position ?? [],
              "camera": scene.cameraPosition ?? [], "objects": tools["objects"] ?? [],
            ]
            info = String(
              decoding: try JSONSerialization.data(withJSONObject: context), as: UTF8.self)
          }
        }
        try Task.checkCancellation()
        let current = try await account()
        let answer = try await current.respond(
          model: model, history: history + [["role": "user", "content": prompt]],
          context: info, parameters: schema
        ) { self.live = $0 }
        try Task.checkCancellation()
        lastUsage = answer.usage
        if let tokens = answer.usage { totalUsage = (totalUsage ?? 0) + tokens }
        var turn = Turn(user: false, text: answer.text, actions: answer.actions, target: stamp)
        if !answer.actions.isEmpty, let stamp {
          guard stamp == session.state.map(SceneTarget.init), session.editing else {
            throw Failure(error: "stale")
          }
          _ = try await session.call("chatReview", turn.fields)
          try Task.checkCancellation()
        } else if edit {
          turn.note = tr("No actions proposed. Nothing changed.")
        }
        turns.append(turn)
        if turns.count > 40 { turns.removeFirst(turns.count - 40) }
        if automatic && turn.canAutoApply {
          await execute(turn, session, center)
        }
      } catch {
        if turns.last?.id == request.id {
          turns.removeLast()
          if draft.isEmpty { draft = prompt }
        }
        throw error
      }
    }
  }

  func apply(_ turn: Turn, _ session: SessionModel, _ center: ModelCenter) {
    run { [self] in await execute(turn, session, center) }
  }

  // Only the native writer receives frame paths. No file data goes back to chat.
  private func movie(_ turn: Turn, _ session: SessionModel) async throws -> URL {
    let scene = try await session.call("chatReview", turn.fields)
    guard let step = turn.actions.first, turn.actions.count == 1,
      let first = step["first"] as? Int, let last = step["last"] as? Int,
      let width = step["width"] as? Int, let samples = step["samples"] as? Int,
      first >= scene.first, first <= last, last <= scene.last, last - first < 120,
      [320, 480, 720, 1080].contains(width), (1...16).contains(samples)
    else { throw Failure(error: "range") }
    let id = UUID().uuidString
    let exports = session.base.appendingPathComponent("Exports")
    let folder = exports.appendingPathComponent(id)
    let output = exports.appendingPathComponent(id + ".mp4")
    var frames = [URL]()
    filming = true
    defer {
      filming = false
      try? FileManager.default.removeItem(at: folder)
    }
    for frame in first...last {
      try Task.checkCancellation()
      guard session.editing, turn.target == session.state.map(SceneTarget.init) else {
        throw Failure(error: "stale")
      }
      live = tr("Rendering") + " \(frame-first+1) / \(last-first+1)"
      let result = try await session.call(
        "sequence",
        [
          "width": width, "samples": samples, "frame": frame, "engine": "CYCLES", "device": "CPU",
          "job": id,
        ])
      guard let path = result.output, turn.target == SceneTarget(result) else {
        throw Failure(error: "render")
      }
      frames.append(URL(fileURLWithPath: path))
    }
    try Task.checkCancellation()
    live = tr("Encoding")
    try await FilmWriter.encode(frames, at: output, fps: scene.fps, hevc: false)
    return output
  }

  private func execute(_ turn: Turn, _ session: SessionModel, _ center: ModelCenter) async {
    guard !Task.isCancelled, session.editing, turn.target == session.state.map(SceneTarget.init),
      turns.contains(where: { $0.id == turn.id && $0.done == nil }), !turn.actions.isEmpty
    else {
      localError = tr("error.stale")
      return
    }
    guard !center.locked, !session.playing, !session.busy else {
      localError = tr("error.busy")
      return
    }
    applying = true
    center.rendering = true
    defer {
      session.refresh()
      center.rendering = false
      applying = false
    }
    do {
      if turn.actions.first?["action"] as? String == "mp4" {
        center.trim()
        let output = try await movie(turn, session)
        if let i = turns.firstIndex(where: { $0.id == turn.id }) {
          turns[i].file = output
          turns[i].done = 1
        }
        feedback(.success)
        return
      }
      let result = try await session.call("chatEdit", turn.fields)
      guard let i = turns.firstIndex(where: { $0.id == turn.id }) else { return }
      guard let data = result.rpc?.data(using: .utf8),
        let receipt = try? JSONDecoder().decode(Receipt.self, from: data)
      else {
        turns[i].target = nil
        throw Failure(error: "failed")
      }
      turns[i].done = receipt.done
      turns[i].backup = receipt.backup
      turns[i].note = receipt.failure.map { tr("error." + $0) } ?? receipt.saved
      turns[i].file = result.output.map { URL(fileURLWithPath: $0) }
      feedback(receipt.failure == nil ? .success : .error)
      if let name = receipt.panel, let panel = Panel(rawValue: name) {
        session.chatPanel = panel
        center.showing = false
      }
    } catch is CancellationError {
      localError = tr("Render cancelled")
    } catch {
      localError = tr("error." + ((error as? Failure)?.error ?? "failed"))
      feedback(.error)
    }
  }
}

struct MadarChatView: View {
  @EnvironmentObject var session: SessionModel
  @Environment(\.scenePhase) private var phase
  @EnvironmentObject private var center: ModelCenter
  @State private var deletion: MadarChat.Turn?
  @State private var showUsage = false
  @State private var web = false
  @AppStorage("madarChatPlanWelcome") private var welcomed = false
  @State private var planAlert = false
  @ObservedObject var room: MadarChat
  private var signedIn: Bool { room.login?.token.isEmpty == false }
  var body: some View {
    VStack(spacing: 0) {
      if signedIn { conversation } else { welcome }
      if let error = room.localError {
        Text(error).font(.footnote).foregroundStyle(.orange).padding(8)
      }
      if let issue = room.issue {
        Text(tr(issue.rawValue)).font(.footnote).foregroundStyle(.orange).padding(8)
      }
      if room.volatile { Text(tr(ChatIssue.storage.rawValue)).font(.caption).padding(6) }
      if room.working && (!signedIn || room.choices.isEmpty) {
        ProgressView().padding()
        Button("Cancel") { room.stop() }.frame(minHeight: 44)
      }
    }
    .navigationTitle("ChatGPT").navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented: $showUsage) { usage }
    .confirmationDialog(
      "Delete selected object",
      isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
      titleVisibility: .visible, presenting: deletion
    ) { turn in
      Button("Delete", role: .destructive) { room.apply(turn, session, center) }
      Button("Cancel", role: .cancel) {}
    } message: { turn in
      Text(turn.target?.object ?? "")
    }
    .interactiveDismissDisabled(room.applying)
    .onChange(of: signedIn, initial: true) { _, active in
      if active && !welcomed { planAlert = true }
    }
    .alert("Using ChatGPT plan", isPresented: $planAlert) {
      Button("Done") { welcomed = true }
      Button("Manage usage") {
        welcomed = true
        showUsage = true
      }
    } message: {
      Text(
        "Messages and recent replies go to OpenAI and use your eligible ChatGPT plan or credits. Scene details are optional."
      )
    }
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          showUsage = true
        } label: {
          Label(
            room.paused ? tr("Limit reached") : room.lastUsage?.formatted() ?? tr("Usage"),
            systemImage: room.paused ? "exclamationmark.circle" : "gauge.with.dots.needle.50percent"
          )
          .labelStyle(.titleAndIcon).font(.caption.bold()).frame(minHeight: 44)
        }.accessibilityLabel("ChatGPT usage")
      }
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Button("Plan and usage") { showUsage = true }
          if signedIn && session.editing {
            Toggle("Share object names, IDs, positions, camera and timing", isOn: $room.sharing)
            Toggle("Auto-apply simple edits", isOn: $room.automatic)
          }
          if signedIn {
            Button("Clear chat", systemImage: "trash") { room.clear() }
            Button("Sign in again", systemImage: "arrow.clockwise") { room.connect(true) }
            Button("Sign out", systemImage: "person.crop.circle.badge.minus", role: .destructive) {
              room.disconnect()
            }
          }
        } label: {
          Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
        }
        .disabled(room.working).accessibilityLabel("Chat settings")
      }
    }
    .task {
      if signedIn && room.choices.isEmpty && !room.working {
        room.run { try await room.loadModels() }
      }
    }
    .onChange(of: phase) { _, next in if next == .background { room.stop() } }
    .onDisappear { room.stop() }

  }
  private var welcome: some View {
    ScrollView {
      VStack(spacing: 20) {
        Image(systemName: "bubble.left.and.bubble.right.fill").font(.system(size: 42))
          .foregroundStyle(.tint).padding(.top, 30)
        Text("Design with ChatGPT").font(.title2.bold())
        Text(
          "Ask about your shot and review edits before applying them. This chat stays separate from your ChatGPT history."
        )
        Text(
          "Messages and recent replies go to OpenAI and use your eligible ChatGPT plan or credits. Scene details are optional."
        )
        .font(.callout).foregroundStyle(.secondary)
        Button {
          room.connect(room.login != nil)
        } label: {
          Text("Continue with ChatGPT").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Color(uiColor: .systemBackground)).background(
              Color.primary, in: Capsule())
        }.disabled(room.working)
        if room.login != nil {
          Button("Use another account") { room.connect(false) }.disabled(room.working)
        }
        Link("Plan and usage", destination: URL(string: "https://chatgpt.com/settings/usage")!)
      }.multilineTextAlignment(.center).padding(.horizontal, 24).padding(.bottom)
    }
  }
  private var conversation: some View {
    VStack(spacing: 4) {
      HStack {
        Text("Using ChatGPT plan").font(.caption).foregroundStyle(.secondary)
        Button("Manage usage") { showUsage = true }.font(.caption.bold()).frame(minHeight: 44)
      }
      if !room.choices.isEmpty {
        Picker("Model", selection: $room.model) {
          ForEach(room.choices) { Text($0.title).tag($0.id) }
        }.pickerStyle(.menu).disabled(room.working)
      } else if !room.working {
        Button("Retry") { room.run { try await room.loadModels() } }
      }
      ScrollViewReader { reader in
        ScrollView {
          LazyVStack(spacing: 14) {
            if room.turns.isEmpty {
              Text(
                session.editing
                  ? tr("Try adding a sphere, moving it up one metre and making it gold.")
                  : tr("Open a project to apply edits in Blender.")
              )
              .foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
            }
            ForEach(room.turns) { turn in card(turn) }
            if room.working {
              if room.live.isEmpty {
                ProgressView()
              } else {
                Text(room.live).frame(maxWidth: .infinity, alignment: .leading)
              }
            }
            Color.clear.frame(height: 1).id("end")
          }.padding(.horizontal, 16)
        }.scrollDismissesKeyboard(.interactively)
          .onChange(of: room.turns.last?.id) { _, _ in reader.scrollTo("end") }
          .onChange(of: room.turns.last?.done) { _, _ in reader.scrollTo("end") }
      }
      if !room.choices.isEmpty { composer }
    }
  }
  private func card(_ turn: MadarChat.Turn) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(turn.text).textSelection(.enabled)
      if !turn.actions.isEmpty, let stamp = turn.target {
        if !stamp.object.isEmpty {
          Label(stamp.object, systemImage: "scope").font(.caption).lineLimit(2)
        }
        ForEach(Array(turn.details.enumerated()), id: \.offset) { _, line in
          Text(line).font(.footnote).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        }
        if let count = turn.done {
          Label(
            tr("Applied") + " \(count)/\(turn.actions.count)",
            systemImage: count == turn.actions.count
              ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
          )
          .font(.headline).foregroundStyle(count == turn.actions.count ? Color.green : Color.orange)
          if let backup = turn.backup {
            Label(backup, systemImage: "externaldrive.badge.checkmark").font(.caption)
              .foregroundStyle(.secondary)
          }
          if let url = turn.file { ShareLink(item: url) }
          Button("Show scene") { center.showing = false }.frame(minHeight: 44)
        } else if session.editing && stamp == session.state.map(SceneTarget.init) {
          if turn.deleting {
            Button("Delete selected object", role: .destructive) { deletion = turn }
              .frame(minHeight: 44).disabled(room.working)
          } else {
            Button("Apply in Blender") { room.apply(turn, session, center) }
              .buttonStyle(.borderedProminent).controlSize(.large).disabled(room.working)
          }
        } else {
          Text(tr("error.stale")).font(.caption).foregroundStyle(.orange)
        }
      }
      if let note = turn.note { Text(note).font(.callout).foregroundStyle(.secondary) }
    }
    .padding(14).background(
      turn.user ? Color.accentColor.opacity(0.16) : Color(uiColor: .secondarySystemBackground),
      in: RoundedRectangle(cornerRadius: 20)
    )
    .frame(maxWidth: .infinity, alignment: turn.user ? .trailing : .leading)
  }

  private var usage: some View {
    NavigationStack {
      List {
        Section {
          LabeledContent("Latest reply", value: room.lastUsage?.formatted() ?? "—")
          LabeledContent("This session", value: room.totalUsage?.formatted() ?? "—")
        } header: {
          Text("Reported tokens")
        } footer: {
          Text(
            "Counts include input and output when reported. Your remaining allowance and reset time are available in ChatGPT settings."
          )
        }
        Section {
          if room.paused {
            Text(tr(ChatIssue.limit.rawValue)).foregroundStyle(.orange)
            Button("Resume sending") {
              room.paused = false
              room.issue = nil
              showUsage = false
            }
          }
          Button("Manage usage") { web = true }.buttonStyle(.borderedProminent)
          if let email = room.login?.email {
            Text(email).font(.caption).foregroundStyle(.secondary)
          }
        }
      }
      .navigationTitle("ChatGPT usage").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { showUsage = false } }
      }
      .sheet(isPresented: $web) { PlanBrowser() }
    }.presentationDetents([.medium, .large])
  }
  private var composer: some View {
    VStack(spacing: 6) {
      if session.editing {
        HStack {
          Picker("Mode", selection: $room.editing) {
            Text("Discuss").tag(false)
            Text("Edit").tag(true)
          }.pickerStyle(.segmented)
          Menu {
            Toggle("Auto-apply simple edits", isOn: $room.automatic)
            Toggle("Share object names, IDs, positions, camera and timing", isOn: $room.sharing)
          } label: {
            Image(systemName: room.sharing ? "square.and.arrow.up.fill" : "slider.horizontal.3")
              .frame(width: 44, height: 44)
          }.accessibilityLabel("Chat settings")
        }.disabled(room.working)
        if room.sharing { Text("Sharing scene details").font(.caption).foregroundStyle(.orange) }
        if room.automatic && room.editing {
          Text("Simple edits apply immediately. Deletion always requires confirmation.").font(
            .caption)
        }
      }
      if room.paused {
        Button("Manage usage") { showUsage = true }.buttonStyle(.borderedProminent).frame(
          minHeight: 44)
      }
      HStack(alignment: .bottom, spacing: 6) {
        TextField("Message ChatGPT", text: $room.draft, axis: .vertical)
          .lineLimit(1...5).padding(.horizontal, 12).frame(minHeight: 44)
          .onChange(of: room.draft) { _, text in
            if text.count > 4000 { room.draft = String(text.prefix(4000)) }
          }
        Button {
          if room.working { room.stop() } else { room.send(session, center) }
        } label: {
          Image(systemName: room.working ? "stop.circle.fill" : "arrow.up.circle.fill")
            .font(.title).frame(width: 44, height: 44)
        }.disabled(
          (room.applying && !room.filming)
            || (!room.working
              && (room.paused || room.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
        )
        .accessibilityLabel(Text(room.working ? tr("Stop") : tr("Send")))
      }.padding(4).modifier(Floating())
    }.padding(.horizontal, 16).padding(.bottom, 8)
  }
}

private struct PlanBrowser: UIViewControllerRepresentable {
  func makeUIViewController(context: Context) -> SFSafariViewController {
    SFSafariViewController(url: URL(string: "https://chatgpt.com/settings/usage")!)
  }
  func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
