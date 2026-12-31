import FoundationModels
import NaturalLanguage
import SwiftUI

@Generable
private struct SceneProposal {
  @Guide(
    description: "Exactly one approved action. Use unsupported for unclear or unrelated requests.",
    .anyOf(["warmLight", "focus", "key", "samples", "roughness", "unsupported"]))
  var action: String
  @Guide(
    description:
      "Integer watts 1 to 2000 for warmLight, 1 to 64 samples, 0 to 100 percent roughness, 0 otherwise."
  )
  var amount: Int
  var valid: Bool {
    switch action {
    case "warmLight": return (1...2000).contains(amount)
    case "key", "focus": return amount == 0
    case "samples": return (1...64).contains(amount)
    case "roughness": return (0...100).contains(amount)
    default: return false
    }
  }
  var label: String {
    switch action {
    case "warmLight": return tr("Warm light behind object") + " · \(amount) W · 2 m + 1 m ↑"
    case "focus": return tr("Focus")
    case "key": return tr("Key transforms")
    case "samples": return "Cycles · \(amount) " + tr("Samples")
    default: return tr("Roughness on copy") + " · \(amount)%"
    }
  }
}

struct LocalAssistant: View {
  @EnvironmentObject var center: ModelCenter
  @EnvironmentObject var session: SessionModel
  let scene: Snapshot
  @State private var text = ""
  @State private var proposal: SceneProposal?
  @State private var selected: SceneTarget?
  @State private var preview: UIImage?
  @State private var task: Task<Void, Never>?
  private var system: SystemLanguageModel { .default }
  var body: some View {
    Form {
      Section("On-device system model") {
        Text(scene.active)
        if system.isAvailable {
          TextField("Describe one change", text: $text, axis: .vertical).lineLimit(2...5)
            .disabled(task != nil)
          Button("Review proposal") { ask() }.disabled(
            text.isEmpty || text.count > 320 || task != nil || center.locked)
        } else {
          Text("System model unavailable on this device.")
        }
      }
      if task != nil { ProgressView() }
      if let proposal {
        Section {
          Text(proposal.label)
          if let preview { Image(uiImage: preview).resizable().scaledToFit() }
          if proposal.action == "warmLight" {
            Button("Preview frame") { execute(proposal, temporary: true) }
          }
          Button("Apply") { execute(proposal, temporary: false) }
          Button("Discard") {
            self.proposal = nil
            preview = nil
          }
        }.disabled(task != nil || center.locked)
      }
    }.navigationTitle("Local assistant")
      .onChange(of: text) { _, _ in
        proposal = nil
        preview = nil
      }
      .onDisappear { task?.cancel() }
  }
  private func ask() {
    guard let language = NLLanguageRecognizer.dominantLanguage(for: text),
      [.arabic, .english].contains(language),
      system.supportsLocale(Locale(identifier: language.rawValue))
    else {
      center.message = tr("Unsupported request language")
      return
    }
    let mark = SceneTarget(scene)
    proposal = nil
    preview = nil
    task = Task {
      defer { task = nil }
      do {
        let agent = LanguageModelSession(
          model: system,
          instructions:
            "Translate one edit of the active object into a proposal. Never run commands. For a warm point light behind the subject choose 350 watts unless specified. Do not invent other edits."
        )
        let response = try await agent.respond(
          to:
            "Active type \(scene.kind), frame \(mark.frame), camera present \(!scene.camera.isEmpty). Request: "
            + text, generating: SceneProposal.self)
        try Task.checkCancellation()
        guard response.content.valid, mark == session.state.map(SceneTarget.init) else {
          throw Failure(error: "unsupported")
        }
        selected = mark
        proposal = response.content
      } catch { center.fail(error) }
    }
  }
  private func execute(_ change: SceneProposal, temporary: Bool) {
    guard change.valid, let selected, selected == session.state.map(SceneTarget.init),
      !center.locked
    else { return }
    var args = selected.fields
    args["action"] = change.action
    args["amount"] = change.amount
    center.rendering = true
    task = Task {
      defer {
        task = nil
        center.rendering = false
      }
      do {
        let result = try await session.call(temporary ? "lightPreview" : "assistantAction", args)
        if temporary, let file = result.output {
          preview = UIImage(contentsOfFile: file)
        } else {
          center.showing = false
          feedback(.success)
        }
      } catch { center.fail(error) }
    }
  }
}
