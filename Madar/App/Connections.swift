import CoreImage
import CryptoKit
import Network
import Security
import SwiftUI
import UniformTypeIdentifiers

// The app never runs the companion executable. TLS terminates on this listener.
private final class PhoneTLS: @unchecked Sendable {
  let listener: NWListener
  let fingerprint: String
  let queue = DispatchQueue(label: "org.madar.pair")
  private var peers = [ObjectIdentifier: NWConnection]()
  private var reading = Set<ObjectIdentifier>()
  private var recent = [TimeInterval]()
  init(ip: String, p12: Data, password: String, lan: Bool) throws {
    let bad = Failure(error: "permission")
    let parts = ip.split(separator: ".").compactMap { UInt8($0) }
    guard parts.count == 4, parts.map(String.init).joined(separator: ".") == ip,
      lan
        ? (parts[0] == 10 || (parts[0] == 192 && parts[1] == 168)
          || (parts[0] == 172 && (16...31).contains(parts[1]))) : ip == "127.0.0.1",
      let address = IPv4Address(ip), let port = NWEndpoint.Port(rawValue: 9555)
    else { throw bad }
    var items: CFArray?
    guard
      SecPKCS12Import(
        p12 as CFData, [kSecImportExportPassphrase as String: password] as CFDictionary, &items)
        == errSecSuccess,
      let record = (items as? [[String: Any]])?.first,
      let raw = record[kSecImportItemIdentity as String]
    else { throw bad }
    guard CFGetTypeID(raw as CFTypeRef) == SecIdentityGetTypeID() else { throw bad }
    let identity = raw as! SecIdentity
    var leaf: SecCertificate?
    guard let wrapped = sec_identity_create(identity),
      SecIdentityCopyCertificate(identity, &leaf) == errSecSuccess, let leaf
    else { throw bad }
    fingerprint = SHA256.hash(data: SecCertificateCopyData(leaf) as Data).map {
      String(format: "%02x", $0)
    }.joined()
    let tls = NWProtocolTLS.Options()
    sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
    sec_protocol_options_set_local_identity(tls.securityProtocolOptions, wrapped)
    let parameters = NWParameters(tls: tls)
    parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(address), port: port)
    parameters.requiredInterfaceType = lan ? .wifi : .loopback
    parameters.includePeerToPeer = false
    listener = try NWListener(using: parameters)
  }
  func stop() {
    listener.cancel()
    queue.async { [self] in
      peers.values.forEach { $0.cancel() }
      peers.removeAll()
    }
  }
  typealias Handler = @Sendable (PhoneRequest) async -> (Int, Data)
  func start(host: String, state: @escaping @Sendable (Bool) -> Void, process: @escaping Handler) {
    listener.stateUpdateHandler = { status in
      switch status {
      case .ready: state(true)
      case .failed(_), .waiting(_): state(false)
      default: break
      }
    }
    listener.newConnectionHandler = { [weak self] peer in
      guard let self else {
        peer.cancel()
        return
      }
      let now = ProcessInfo.processInfo.systemUptime
      self.recent.removeAll { now - $0 > 60 }
      guard self.peers.count < 4, self.recent.count < 90 else {
        peer.cancel()
        return
      }
      self.recent.append(now)
      let key = ObjectIdentifier(peer)
      self.peers[key] = peer
      self.reading.insert(key)
      peer.stateUpdateHandler = { [weak self] event in
        switch event {
        case .failed(_), .cancelled:
          self?.peers[key] = nil
          self?.reading.remove(key)
        default: break
        }
      }
      peer.start(queue: self.queue)
      self.queue.asyncAfter(deadline: .now() + 10) { [weak self, weak peer] in
        if self?.reading.remove(key) != nil { peer?.cancel() }
      }
      self.receive(peer, Data(), host, now, process)
    }
    listener.start(queue: queue)
  }
  private func receive(
    _ peer: NWConnection, _ buffer: Data, _ host: String, _ started: TimeInterval,
    _ handler: @escaping Handler
  ) {
    peer.receive(minimumIncompleteLength: 1, maximumLength: 32768) {
      [weak self] part, _, complete, error in
      guard let self, error == nil, let part, ProcessInfo.processInfo.systemUptime - started < 10
      else {
        peer.cancel()
        return
      }
      let data = buffer + part
      do {
        if let request = try PhoneRequest.parse(data, host: host) {
          self.reading.remove(ObjectIdentifier(peer))
          Task {
            let (status, answer) = await handler(request)
            self.answer(peer, status, answer)
          }
        } else if complete {
          peer.cancel()
        } else {
          self.receive(peer, data, host, started, handler)
        }
      } catch let error as PhoneRequest.Reject { self.answer(peer, error.code, Data()) } catch {
        self.answer(peer, 400, Data())
      }
    }
  }
  private func answer(_ peer: NWConnection, _ code: Int, _ data: Data) {
    var bytes = Data(
      "HTTP/1.1 \(code) Madar\r\nConnection: close\r\nCache-Control: no-store\r\nContent-Type: application/json\r\nContent-Length: \(data.count)\r\n\r\n"
        .utf8)
    bytes.append(data)
    peer.send(content: bytes, completion: .contentProcessed { _ in peer.cancel() })
  }
}

@MainActor final class ConnectionCenter: ObservableObject {
  struct Consent: Identifiable {
    let id = UUID()
    let title, body: String
    let destructive: Bool
  }
  @Published var consent: Consent?
  @Published private(set) var online = false
  @Published private(set) var qr: String?
  @Published private(set) var paired = false
  @Published private(set) var audit = [String]()
  @Published var permissions: Set<MadarToolRegistry.Scope> = [.read]
  private var answer: CheckedContinuation<Bool, Never>?
  private var service: PhoneTLS?
  private var pairing = "", bearer = "", client = ""
  private var expiry = Date.distantPast
  private var target: SceneTarget?
  @Published private(set) var progress = ""
  private var runner: Task<Void, Never>?
  private var lastFrame: Record?
  private var runningID = ""
  private var pausePending = false
  func pauseRender() {
    runner?.cancel()
    if runner != nil { progress = tr("Stopping after current frame") }
  }
  private func drive(_ initial: Record, session: SessionModel, id: String) {
    guard runner == nil, let job = initial["job"] as? String,
      initial["status"] as? String == "queued",
      permissions.contains(.render), let models = session.models
    else { return }
    runningID = job
    lastFrame = initial
    runner = Task {
      defer {
        if client == id && !runningID.isEmpty && lastFrame?["status"] as? String != "complete" {
          let stopped = runningID
          Task { _ = try? await session.call("pauseRemote", ["client": id, "job": stopped]) }
        }
        runner = nil
        runningID = ""
      }
      do {
        try await models.reserve("render")
        defer { models.current = nil }
        while self.client == id && online && Date() < expiry && permissions.contains(.render) {
          try Task.checkCancellation()
          if pausePending {
            try await Task.sleep(for: .milliseconds(50))
            continue
          }
          guard session.editing, !session.playing, !session.busy, !session.importing,
            session.panel != .camera
          else { throw Failure(error: "busy") }
          try RuntimeModel.checkBudget(384 << 20)
          let reply = try await session.call("remoteFrame", ["client": id, "job": job])
          guard self.client == id, let json = reply.rpc,
            let result = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? Record,
            let completed = result["completed"] as? [Int], let total = result["total"] as? Int
          else { throw Failure(error: "stale") }
          lastFrame = result
          progress = "Cycles · CPU · " + String(completed.count) + " / " + String(total)
          if result["status"] as? String == "complete" { return }
          try await Task.sleep(for: .milliseconds(150))
        }
      } catch {
        if self.client == id { progress = tr("Paused. Review the project before resuming.") }
      }
    }
  }
  // Read only this paired client's in-memory progress. Never block behind Cycles.
  private func statusReply(_ msg: Record, _ parameters: Record) -> (Int, Data)? {
    guard msg["jsonrpc"] as? String == "2.0", msg["method"] as? String == "tools/call",
      let rid = msg["id"], rid is String || rid is Int,
      parameters["name"] as? String == "madar_job_status",
      let args = parameters["arguments"] as? Record,
      args.count == 1, !runningID.isEmpty, args["job"] as? String == runningID,
      let current = lastFrame, permissions.contains(.render)
    else { return nil }
    guard let bytes = try? JSONSerialization.data(withJSONObject: current) else { return nil }
    var result: Record = [
      "isError": false, "structuredContent": current,
      "content": [["type": "text", "text": String(decoding: bytes, as: UTF8.self)]],
    ]
    if let meta = parameters["_meta"] as? Record,
      meta[MadarToolRegistry.prefix + "protocolVersion"] as? String == MadarToolRegistry.version
    {
      result["resultType"] = "complete"
      result["_meta"] = [
        MadarToolRegistry.prefix + "serverInfo": ["name": "Madar", "version": "2.0.2"]
      ]
    }
    guard
      let reply = try? JSONSerialization.data(
        withJSONObject: ["jsonrpc": "2.0", "id": rid, "result": result] as Record)
    else { return nil }
    return (200, reply)
  }
  private var active = false
  weak var session: SessionModel?
  func log(_ line: String) { audit = Array(([line] + audit).prefix(24)) }
  func clear() { audit = [] }
  func resolve(_ allow: Bool) {
    let pending = answer
    answer = nil
    consent = nil
    pending?.resume(returning: allow)
  }
  private func review(_ title: String, _ body: String, danger: Bool = false) async -> Bool {
    guard answer == nil, online else { return false }
    let item = Consent(title: title, body: body, destructive: danger)
    return await withCheckedContinuation { continuation in
      answer = continuation
      consent = item
      Task { [weak self] in
        try? await Task.sleep(for: .seconds(45))
        if self?.consent?.id == item.id { self?.resolve(false) }
      }
    }
  }
  func stop() {
    resolve(false)
    pauseRender()
    lastFrame = nil
    runningID = ""
    progress = ""
    service?.stop()
    service = nil
    online = false
    qr = nil
    bearer = ""
    pairing = ""
    paired = false
    permissions = [.read]
    target = nil
    let old = client
    client = ""
    if !old.isEmpty {
      log(tr("Disconnected"))
      if let session {
        Task { _ = try? await session.call("gateway", ["client": old, "revoke": true]) }
      }
    }
  }
  private static func secret() throws -> String {
    var bytes = [UInt8](repeating: 0, count: 32)
    guard SecRandomCopyBytes(kSecRandomDefault, 32, &bytes) == errSecSuccess else {
      throw Failure(error: "permission")
    }
    return Data(bytes).base64EncodedString()
  }
  func start(ip: String, lan: Bool, p12: Data, password: String) throws {
    guard let session, session.editing, let state = session.state, !state.file.isEmpty else {
      throw Failure(error: "select")
    }
    stop()
    let tls = try PhoneTLS(ip: ip, p12: p12, password: password, lan: lan)
    pairing = try Self.secret()
    client = UUID().uuidString
    target = SceneTarget(state)
    service = tls
    let host = ip + ":9555"
    let id = client
    let fingerprint = tls.fingerprint
    tls.start(
      host: host,
      state: { [weak self] ok in
        Task { @MainActor in
          guard let self, self.client == id else { return }
          if !ok {
            self.stop()
            self.log(tr("Check Wi-Fi, IP and local network access"))
            return
          }
          self.online = true
          self.expiry = Date().addingTimeInterval(120)
          let invite: [String: Any] = [
            "endpoint": "https://" + host + "/mcp", "token": self.pairing,
            "expires": self.expiry.timeIntervalSince1970, "fingerprint": fingerprint,
          ]
          if let data = try? JSONSerialization.data(withJSONObject: invite) {
            self.qr = String(decoding: data, as: UTF8.self)
          }
          try? await Task.sleep(for: .seconds(120))
          if self.client == id && !self.paired { self.stop() }
        }
      },
      process: { [weak self] request in
        guard let self else { return (403, Data()) }
        return await self.route(request, id: id)
      })
  }
  private func route(_ request: PhoneRequest, id: String) async -> (Int, Data) {
    guard client == id, online, Date() < expiry, UIApplication.shared.isProtectedDataAvailable,
      UIApplication.shared.applicationState == .active,
      let session, session.editing, let scene = session.state,
      target?.document == scene.file, target?.rev == scene.rev
    else { return (403, Data()) }
    let auth = request.headers["authorization"]
    let msg = request.message
    if request.path == "/pair" {
      guard !paired, !pairing.isEmpty, auth == "Bearer " + pairing,
        let code = msg["code"] as? String,
        code.range(of: "^[0-9]{6}$", options: .regularExpression) != nil,
        msg["name"] as? String == "Codex"
      else { return (401, Data()) }
      pairing = ""
      qr = nil
      guard
        await review(
          tr("Pair with Codex?"),
          "\(scene.title)\n\(tr("Compare the code on both devices"))\n\(code)"), client == id,
        Date() < expiry,
        let secret = try? Self.secret()
      else { return (403, Data()) }
      bearer = secret
      expiry = Date().addingTimeInterval(1800)
      paired = true
      log(tr("Codex · Read only"))
      Task { [weak self] in
        try? await Task.sleep(for: .seconds(1800))
        if self?.client == id { self?.stop() }
      }
      return (
        200,
        (try? JSONSerialization.data(
          withJSONObject: ["token": secret, "expires": expiry.timeIntervalSince1970]
            as [String: Any])) ?? Data()
      )
    }
    guard paired, !bearer.isEmpty, auth == "Bearer " + bearer else { return (401, Data()) }
    if msg["method"] as? String == "notifications/cancelled" {
      if let p = msg["params"] as? [String: Any], let requestID = p["requestId"],
        String(describing: requestID) == pendingID
      {
        resolve(false)
      }
      return (202, Data())
    }
    let params = msg["params"] as? Record ?? [:]
    if let cached = statusReply(msg, params) { return cached }
    let cancelOwn =
      msg["method"] as? String == "tools/call" && params["name"] as? String == "madar_job_cancel"
      && !runningID.isEmpty && (params["arguments"] as? Record)?["job"] as? String == runningID
    guard !active, session.availableForPeer || cancelOwn else { return (409, Data()) }
    if cancelOwn { pausePending = true }
    defer { pausePending = false }
    active = true
    defer {
      active = false
      pendingID = nil
    }
    pendingID = msg["id"].map { String(describing: $0) }
    do {
      var args: [String: Any] = ["client": id, "message": msg]
      var value = try await session.call("gateway", args)
      if let ticket = value.ticket, let detail = value.review, let raw = value.scope,
        let scope = MadarToolRegistry.Scope(rawValue: raw)
      {
        let share = scope == .preview
        guard permissions.contains(scope), !share || permissions.contains(.share) else {
          log(tr("Permission required") + " · " + tr(raw))
          return denied(msg)
        }
        let description =
          scene.title + "\n" + detail
          + (share ? "\n" + tr("Send up to two 320 px PNG frames to Codex · Cycles CPU × 1") : "")
        guard await review("Codex · " + tr(raw), description, danger: scope == .delete),
          client == id, Date() < expiry, session.availableForPeer || cancelOwn,
          permissions.contains(scope), !share || permissions.contains(.share)
        else { return denied(msg) }
        args["ticket"] = ticket
        value = try await session.call("gateway", args)
        if scope == .render, let result = try? PlanAssistant.result(value) {
          if cancelOwn { pauseRender() } else { drive(result, session: session, id: id) }
        }
        log("Codex · " + tr(raw))
        if scope == .save { session.refresh() }
      }
      guard client == id, Date() < expiry else { return (403, Data()) }
      guard let rpc = value.rpc, !rpc.isEmpty else { return (202, Data()) }
      let files = value.reviewFiles ?? []
      if !files.isEmpty && (!permissions.contains(.share) || !permissions.contains(.preview)) {
        return denied(msg)
      }
      let folder = session.base.appendingPathComponent("Exports/Review")
      let data = try await Task.detached { try Self.serialized(rpc, files, folder) }.value
      guard client == id, online, Date() < expiry else { return (403, Data()) }
      return (200, data)
    } catch {
      log(tr("Tool unavailable"))
      return (409, Data())
    }
  }
  private var pendingID: String?
  private func denied(_ msg: [String: Any]) -> (Int, Data) {
    let value: [String: Any] = [
      "jsonrpc": "2.0", "id": msg["id"] ?? NSNull(),
      "error": ["code": -32001, "message": "Phone permission required"] as [String: Any],
    ]
    return (200, (try? JSONSerialization.data(withJSONObject: value)) ?? Data())
  }
  nonisolated static func serialized(_ rpc: String, _ files: [String], _ folder: URL) throws -> Data
  {
    let raw = Data(rpc.utf8)
    if files.isEmpty { return raw }
    guard var message = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
      var result = message["result"] as? [String: Any], files.count <= 2
    else { throw Failure(error: "invalid") }
    for file in files {
      let url = folder.appendingPathComponent(file)
      guard file.range(of: "^[a-f0-9]{32}\\.png$", options: .regularExpression) != nil,
        try ProjectPath.identifier(url, under: folder) == file, try ProjectPath.validatePNG(url)
      else { throw Failure(error: "limit") }
      let bytes = try Data(contentsOf: url).base64EncodedString()
      if var items = result["contents"] as? [[String: Any]], items.count == 1 {
        items[0]["blob"] = bytes
        result["contents"] = items
      } else if var items = result["content"] as? [[String: Any]] {
        items.append(["type": "image", "mimeType": "image/png", "data": bytes])
        result["content"] = items
      }
    }
    message["result"] = result
    let data = try JSONSerialization.data(withJSONObject: message)
    guard data.count <= 1_048_576 else { throw Failure(error: "limit") }
    return data
  }
}

extension ProjectPath {
  static func validatePNG(_ url: URL) throws -> Bool {
    let a = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
    return a.isSymbolicLink != true && a.isRegularFile == true && (a.fileSize ?? Int.max) < 740000
  }
}

struct PairingView: View {
  @EnvironmentObject var models: ModelCenter
  @EnvironmentObject var connections: ConnectionCenter
  @EnvironmentObject var session: SessionModel
  @State private var lan = false
  @State private var ip = ""
  @State private var password = ""
  @State private var pick = false
  @State private var importing = false
  var body: some View {
    Form {
      Section {
        NavigationLink { MadarChatView(room:models.chat) } label: {
          Label("ChatGPT",systemImage:"bubble.left.and.bubble.right")
        }
      }
      Section("Madar MCP") {
        LabeledContent("Server", value: tr(connections.online ? "Connected" : "Off"))
        if connections.online {
          if let qr = connections.qr {
            if let filter = CIFilter(
              name: "CIQRCodeGenerator", parameters: ["inputMessage": Data(qr.utf8)]),
              let image = filter.outputImage
            {
              Image(
                uiImage: UIImage(ciImage: image.transformed(by: CGAffineTransform(scaleX: 6, y: 6)))
              )
              .interpolation(.none).resizable().scaledToFit().padding(12).background(.white)
              .accessibilityLabel("One-time pairing QR")
            }
            Text("Scan with your Mac. This code expires in two minutes.").font(.footnote)
          }
          if connections.paired {
            Label("Codex", systemImage: "macbook")
            Text("This project only. Each change needs approval.").font(.footnote)
            if !connections.progress.isEmpty {
              Text(connections.progress).monospacedDigit()
              Button("Stop after frame") { connections.pauseRender() }
            }
            ForEach(MadarToolRegistry.Scope.allCases.filter { $0 != .read }, id: \.self) { scope in
              Toggle(
                tr(scope.rawValue),
                isOn: Binding(
                  get: { connections.permissions.contains(scope) },
                  set: { allow in
                    if allow {
                      connections.permissions.insert(scope)
                    } else {
                      connections.permissions.remove(scope)
                    }
                  }))
            }
          }
          Button("Disconnect and forget", role: .destructive) { connections.stop() }
        } else {
          Toggle("Allow local Wi-Fi", isOn: $lan)
          if lan { TextField("iPhone Wi-Fi IPv4", text: $ip).keyboardType(.decimalPad) }
          SecureField("Certificate password", text: $password)
          Button("Select .p12 and start", systemImage: "lock.shield") { pick = true }
            .disabled(!session.editing || importing || (lan && ip.isEmpty))
          Text("Use a certificate matching this IP. Access ends when you leave the app.").font(
            .footnote)
        }
      }
      Section {
        NavigationLink("External MCP servers") { ExternalServers() }
      }
      Section("Local activity") {
        ForEach(Array(connections.audit.enumerated()), id: \.offset) { entry in Text(entry.element)
        }
        Button("Clear log") { connections.clear() }
      }
    }.navigationTitle("Connections")
      .fileImporter(isPresented: $pick, allowedContentTypes: [.data]) { result in
        guard case .success(let url) = result else { return }
        let pw = password
        password = ""
        importing = true
        Task {
          defer { importing = false }
          do {
            let p12 = try await Task.detached {
              let grant = url.startAccessingSecurityScopedResource()
              defer { if grant { url.stopAccessingSecurityScopedResource() } }
              guard url.pathExtension.lowercased() == "p12",
                try (url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) < 131072
              else { throw Failure(error: "invalid") }
              return try Data(contentsOf: url)
            }.value
            guard UIApplication.shared.applicationState == .active else { return }
            try connections.start(ip: lan ? ip : "127.0.0.1", lan: lan, p12: p12, password: pw)
          } catch { connections.log(tr("Check Wi-Fi, IP and certificate")) }
        }
      }
  }
}

struct ConsentBanner: ViewModifier {
  @ObservedObject var manager: ConnectionCenter
  var presented = true
  func body(content: Content) -> some View {
    content.alert(
      manager.consent?.title ?? "",
      isPresented: Binding(
        get: { presented && manager.consent != nil },
        set: { if !$0 { Task { @MainActor in manager.resolve(false) } } })
    ) {
      Button("Deny", role: .cancel) { manager.resolve(false) }
      Button("Approve once", role: manager.consent?.destructive == true ? .destructive : nil) {
        manager.resolve(true)
      }
    } message: {
      Text(manager.consent?.body ?? "")
    }
  }
}

struct PlanAssistant: View {
  @EnvironmentObject var center: ModelCenter
  @EnvironmentObject var session: SessionModel
  init(suggested: [MadarToolRegistry.Step] = [], target: SceneTarget? = nil) {
    _steps = State(initialValue:suggested)
    _stamp = State(initialValue:target)
  }
  @State private var useQwen = false
  @State private var text = ""
  @State private var steps = [MadarToolRegistry.Step]()
  @State private var stamp: SceneTarget?
  @State private var planID: String?
  @State private var previews = [UIImage]()
  @State private var work: Task<Void, Never>?
  @State private var status = ""
  @State private var user = UUID().uuidString
  @State private var timing = ""
  @Environment(\.accessibilityReduceMotion) var reduce
  private func clear() {
    planID = nil
    previews = []
    timing = ""
  }
  private func propose() {
    clear()
    steps = []
    status = ""
    do {
      guard let state = session.state, !state.active.isEmpty else { throw Failure(error: "select") }
      let captured = SceneTarget(state)
      if useQwen {
        guard
          let model = RuntimeModel.all.first(where: { $0.id == "qwen" && $0.ready && $0.supported })
        else { throw Failure(error: "model") }
        let request = text
        work = Task {
          defer { work = nil }
          do {
            try await center.reserve("qwen")
            defer { center.current = nil }
            let proposed = try await model.classify(request)
            try Task.checkCancellation()
            guard text == request, captured == session.state.map(SceneTarget.init) else {
              throw Failure(error: "stale")
            }
            steps = proposed
            stamp = captured
          } catch is CancellationError {} catch {
            status = tr("No approved match. Try a more specific command or choose Simple commands.")
          }
        }
      } else {
        steps = try MadarToolRegistry.plan(text)
        stamp = captured
      }
    } catch { status = tr("Specify a warm light, camera approach or roughness.") }
  }
  // Local calls use the same engine validation without opening a listener.
  private func execute(_ applying: Bool) {
    guard let stamp, session.state.map(SceneTarget.init) == stamp, work == nil, !center.locked
    else {
      status = tr("error.stale")
      return
    }
    let proposal = steps
    let approved = planID
    guard !applying || approved != nil else { return }
    work = Task {
      defer {
        work = nil
        center.rendering = false
      }
      center.rendering = true
      status = ""
      do {
        var payload: [String: Any] = [
          "client": user, "message": MadarToolRegistry.request("scene_get", args: [:]),
        ]
        let current = try await session.call("gateway", payload)
        guard SceneTarget(current) == stamp,
          let target = try Self.result(current)["target"] as? String
        else { throw Failure(error: "stale") }
        var args: [String: Any] = ["operationID": UUID().uuidString, "target": target]
        if let approved, applying {
          args["plan"] = approved
        } else {
          args["steps"] = proposal.map(\.json)
        }
        payload["message"] = MadarToolRegistry.request(
          applying ? "plan_apply" : "plan_preview", args: args)
        let review = try await session.call("gateway", payload)
        guard let ticket = review.ticket else {
          _ = try Self.result(review)
          throw Failure(error: "stale")
        }
        try Task.checkCancellation()
        guard SceneTarget(review) == stamp, steps == proposal else { throw Failure(error: "stale") }
        payload["ticket"] = ticket
        let response = try await session.call("gateway", payload)
        let report = try Self.result(response)
        try Task.checkCancellation()
        if applying {
          clear()
          steps = []
          status = tr("Applied · undo available")
          feedback(.success)
          session.refresh()
        } else {
          guard SceneTarget(response) == stamp, let names = response.reviewFiles, names.count == 2,
            let ref = report["plan"] as? String
          else { throw Failure(error: "stale") }
          let folder = session.base.appendingPathComponent("Exports/Review")
          let bytes = try await Task.detached {
            try names.map { try Data(contentsOf: folder.appendingPathComponent($0)) }
          }.value
          try Task.checkCancellation()
          previews = bytes.compactMap { UIImage(data: $0) }
          guard previews.count == 2, session.state.map(SceneTarget.init) == stamp else {
            throw Failure(error: "stale")
          }
          planID = ref
          timing = "\(report["start"] as? Int ?? 0) → \(report["end"] as? Int ?? 0)"
        }
      } catch {
        clear()
        if !(error is CancellationError) {
          status = tr("error." + ((error as? Failure)?.error ?? "failed"))
        }
      }
    }
  }
  static func result(_ value: Snapshot) throws -> [String: Any] {
    guard let rpc = value.rpc,
      let object = try JSONSerialization.jsonObject(with: Data(rpc.utf8)) as? [String: Any],
      let result = object["result"] as? [String: Any],
      let data = result["structuredContent"] as? [String: Any]
    else { throw Failure(error: "unsupported") }
    if let reason = data["reason"] as? String { throw Failure(error: reason) }
    return data
  }
  var body: some View {
    Form {
      Section {
        Label("On this iPhone", systemImage: "iphone")
        if RuntimeModel.all.contains(where: { $0.id == "qwen" && $0.ready && $0.supported }) {
          Picker("Assistant", selection: $useQwen) {
            Text("Simple commands").tag(false)
            Text("Qwen3 · CPU").tag(true)
          }.onChange(of: useQwen) { _, _ in
            clear()
            steps = []
          }
        }
        if let model = RuntimeModel.all.first(where: {
          $0.id == "whisper" && $0.ready && $0.supported
        }) {
          VoiceDraft(model: model, text: $text)
        }
        TextField("Describe the change", text: $text, axis: .vertical).lineLimit(2...5)
          .onChange(of: text) { _, _ in
            clear()
            steps = []
            status = ""
          }
        if MadarToolRegistry.wantsTile(text) {
          NavigationLink("Review zellige workflow") { WorkflowStudio(initialTemplate: "zellige") }
        } else {
          Button("Review proposal") { propose() }.disabled(
            center.locked || text.isEmpty || text.count > 320)
        }
        if let s = session.state {
          NavigationLink("Apple system model") { LocalAssistant(scene: s) }
        }
      }.disabled(work != nil)
      if !steps.isEmpty {
        Section {
          ForEach(steps.indices, id: \.self) { i in
            let kind = steps[i].action
            let range: ClosedRange<Double> =
              kind == .warm ? 1...2000 : kind == .roughness ? 0...100 : 1...30
            Stepper(
              tr(kind.rawValue) + " · " + String(Int(steps[i].amount))
                + (kind == .warm ? " W" : kind == .dolly ? " s" : "%"),
              value: Binding(
                get: { steps[i].amount },
                set: {
                  steps[i].amount = $0
                  clear()
                }), in: range, step: kind == .warm ? 10 : 1)
          }
          Button("Preview two frames", systemImage: "rectangle.split.2x1") { execute(false) }
          if previews.count == 2 {
            HStack {
              ForEach(previews.indices, id: \.self) { i in
                Image(uiImage: previews[i]).resizable().scaledToFit().accessibilityLabel(
                  String(i + 1))
              }
            }
            Text(timing).monospacedDigit()
            Button("Apply once", systemImage: "checkmark.circle.fill") { execute(true) }
              .buttonStyle(.borderedProminent)
          }
        } header: {
          Text(session.state?.active ?? "")
        } footer: {
          Text("Applying creates a safety copy. Existing camera keys are protected.")
        }.disabled(work != nil)
      }
      if work != nil {
        ProgressView()
        Button("Stop", role: .cancel) { work?.cancel() }
      }
      if !status.isEmpty { Text(status) }
      Button("Undo", systemImage: "arrow.uturn.backward") {
        session.send("undo")
        clear()
      }.disabled(work != nil || center.locked)
    }.navigationTitle("Local assistant")
      .onDisappear { work?.cancel() }
  }
}
