import SwiftUI

@MainActor final class MadarChat: ObservableObject {
  struct Turn: Identifiable {
    let id = UUID()
    let user: Bool
    let text: String
    var steps: [MadarToolRegistry.Step] = []
    var target: SceneTarget?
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
    turns = []
    draft = ""
    live = ""
    sharing = false
  }
  func stop() {
    generation = UUID()
    job?.cancel()
    job = nil
    working = false
    live = ""
  }
  func run(_ work: @escaping @MainActor () async throws -> Void) {
    guard !working else { return }
    issue = nil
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
        if id == generation && !Task.isCancelled { issue = (error as? ChatIssue) ?? .network }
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
    var signedOut = old
    signedOut.token = ""
    signedOut.refresh = ""
    signedOut.expiry = .distantPast
    retain(signedOut)
    choices = []
    model = ""
    run { if !(await old.revoke()) { throw ChatIssue.revoke } }
  }
  func send(_ scene: Snapshot?) {
    let prompt = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !working, !prompt.isEmpty, prompt.count <= 4000, !model.isEmpty else { return }
    var info = "Not shared"
    if sharing, let scene {
      info =
        "Active type \(scene.kind), frame \(scene.frame) of \(scene.last), fps \(scene.fps), camera \(!scene.camera.isEmpty), lens \(scene.lens) mm, size \(scene.width)x\(scene.height)"
    }
    let stamp = scene.map(SceneTarget.init)
    let history = turns.suffix(12).map {
      ["role": $0.user ? "user" : "assistant", "content": String($0.text.prefix(5000))]
    }
    draft = ""
    let request = Turn(user: true, text: prompt)
    turns.append(request)
    run { [self] in
      do {
        let current = try await account()
        let answer = try await current.respond(
          model: model, history: history + [["role": "user", "content": prompt]], context: info
        ) {
          self.live = $0.components(separatedBy: "\nMADAR ").first ?? ""
        }
        try Task.checkCancellation()
        let steps = ChatContract.proposal(answer) ?? []
        let message =
          steps.isEmpty ? answer : answer.split(separator: "\n").dropLast().joined(separator: "\n")
        turns.append(
          Turn(
            user: false, text: message.isEmpty ? tr("Review proposal") : message, steps: steps,
            target: stamp))
        if turns.count > 40 { turns.removeFirst(turns.count - 40) }
      } catch {
        if turns.last?.id == request.id {
          turns.removeLast()
          if draft.isEmpty { draft = prompt }
        }
        throw error
      }
    }
  }
}

struct MadarChatView: View {
  @EnvironmentObject var session: SessionModel
  @Environment(\.scenePhase) private var phase
  @ObservedObject var room: MadarChat
  private var signedIn: Bool { room.login?.token.isEmpty == false }
  var body: some View {
    VStack(spacing: 0) {
      if signedIn { conversation } else { welcome }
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
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Link("Plan and usage", destination: URL(string: "https://chatgpt.com/settings/usage")!)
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
      Text(room.login?.email ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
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
              Text("Ask about lighting, camera movement or surface roughness.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
            }
            ForEach(room.turns) { turn in
              VStack(alignment: .leading, spacing: 10) {
                Text(turn.text).textSelection(.enabled)
                if !turn.steps.isEmpty, let stamp = turn.target {
                  NavigationLink {
                    PlanAssistant(suggested: turn.steps, target: stamp)
                  } label: {
                    Label("Review proposal", systemImage: "slider.horizontal.3")
                  }
                  .disabled(stamp != session.state.map(SceneTarget.init) || room.working)
                }
              }
              .padding(14).background(
                turn.user
                  ? Color.accentColor.opacity(0.16) : Color(uiColor: .secondarySystemBackground),
                in: RoundedRectangle(cornerRadius: 20)
              )
              .frame(maxWidth: .infinity, alignment: turn.user ? .trailing : .leading)
            }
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
          .onChange(of: room.turns.count) { _, _ in reader.scrollTo("end") }
      }
      if !room.choices.isEmpty { composer }
    }
  }
  private var composer: some View {
    VStack(spacing: 6) {
      if session.editing {
        Toggle(isOn: $room.sharing) {
          Text("Share selection type, timing, lens and resolution").font(.caption)
        }.disabled(room.working)
      }
      HStack(alignment: .bottom, spacing: 6) {
        TextField("Message ChatGPT", text: $room.draft, axis: .vertical)
          .lineLimit(1...5).padding(.horizontal, 12).frame(minHeight: 44)
          .onChange(of: room.draft) { _, text in
            if text.count > 4000 { room.draft = String(text.prefix(4000)) }
          }
        Button {
          if room.working { room.stop() } else { room.send(session.editing ? session.state : nil) }
        } label: {
          Image(systemName: room.working ? "stop.circle.fill" : "arrow.up.circle.fill")
            .font(.title).frame(width: 44, height: 44)
        }.disabled(
          !room.working && room.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
        .accessibilityLabel(Text(room.working ? tr("Stop") : tr("Send")))
      }.padding(4).modifier(Floating())
    }.padding(.horizontal, 16).padding(.bottom, 8)
  }
}
