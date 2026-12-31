import CryptoKit
import ImageIO
import Security
import SwiftUI
import UniformTypeIdentifiers

enum PrivateStore {
  static func save(_ secret: String, for host: String) throws {
    let fields: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: host,
      kSecAttrService as String: "org.madar.connections",
    ]
    if secret.isEmpty {
      SecItemDelete(fields as CFDictionary)
      return
    }
    var record = fields
    record[kSecValueData as String] = Data(secret.utf8)
    record[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    record[kSecAttrSynchronizable as String] = false
    var rc = SecItemAdd(record as CFDictionary, nil)
    if rc == errSecDuplicateItem {
      rc = SecItemUpdate(
        fields as CFDictionary, [kSecValueData as String: Data(secret.utf8)] as CFDictionary)
    }
    guard rc == errSecSuccess else { throw Failure(error: "permission") }
  }
  static func load(_ host: String) -> String? {
    let fields: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: host,
      kSecAttrService as String: "org.madar.connections", kSecReturnData as String: true,
    ]
    var value: CFTypeRef?
    guard SecItemCopyMatching(fields as CFDictionary, &value) == errSecSuccess,
      let bytes = value as? Data
    else { return nil }
    return String(decoding: bytes, as: UTF8.self)
  }
}

struct ExternalServers: View {
  @EnvironmentObject var session: SessionModel
  @State private var address = ""
  @State private var secret = ""
  @AppStorage("trustedMCP") private var saved = ""
  private var account: String { "mcp|" + address }
  @State private var detail = [String: [String]]()
  @State private var remote: RemoteCatalog?
  @State private var items = [RemoteCatalog.Swatch]()
  @State private var status = ""
  @State private var busy = false
  @State private var selected: RemoteCatalog.Swatch?
  @State private var stamp: SceneTarget?
  var body: some View {
    Form {
      Section {
        TextField("https://…/mcp", text: $address).textInputAutocapitalization(.never)
          .autocorrectionDisabled().keyboardType(.URL)
        SecureField("Access token", text: $secret)
        if !saved.isEmpty && address != saved { Button("Load") { address = saved } }
        HStack {
          Button("Remember") {
            do {
              let origin = try IsolatedSession(address: address, secret: secret)
              guard origin.base.query == nil else { return }
              try PrivateStore.save(secret, for: account)
              saved = address
            } catch { status = tr("Keychain unavailable") }
          }.disabled(address.isEmpty)
          Button("Load") { secret = PrivateStore.load(account) ?? "" }.disabled(address.isEmpty)
          Button("Forget") {
            try? PrivateStore.save("", for: account)
            secret = ""
            if saved == address { saved = "" }
          }
        }.buttonStyle(.bordered)
        Button("Connect and list capabilities") { probe() }.disabled(address.isEmpty || busy)
      } footer: {
        Text("Sends client information and list requests only. No project data.")
      }
      ForEach(detail.keys.sorted(), id: \.self) { key in
        DisclosureGroup(key) {
          ForEach(Array((detail[key] ?? []).enumerated()), id: \.offset) { row in
            Text(verbatim: row.element)
          }
        }
      }
      if detail["tools"]?.contains("materials_list") == true {
        Section {
          Button("Request materials_list · {}") { load() }.disabled(busy)
          ForEach(items.indices, id: \.self) { i in
            let it = items[i]
            Button {
              selected = it
              stamp = session.state.map(SceneTarget.init)
            } label: {
              HStack {
                Color(.sRGBLinear, red: it.rgb[0], green: it.rgb[1], blue: it.rgb[2]).frame(
                  width: 38, height: 38
                ).clipShape(Circle())
                Text(verbatim: it.id)
              }
            }.disabled(!session.editing || session.state?.kind != "MESH")
          }
        }
      }
      if busy { ProgressView() }
      if !status.isEmpty { Text(status) }
    }.navigationTitle("External MCP servers")
      .onChange(of: address) { _, _ in
        reset()
        secret = ""
      }
      .onChange(of: secret) { _, _ in reset() }
      .confirmationDialog(
        "Apply to a material copy?",
        isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })
      ) {
        if let it = selected { Button("Apply") { importColor(it) } }
      } message: {
        Text(address + "\n" + (selected?.id ?? ""))
      }
  }
  func reset() {
    items = []
    detail = [:]
    remote = nil
    status = ""
  }
  func probe() {
    reset()
    let host = address
    let key = secret
    busy = true
    Task {
      defer { busy = false }
      do {
        let client = try RemoteCatalog(address: host, token: key)
        let info = try await client.describe()
        guard host == address, key == secret else { return }
        detail = info
        remote = client
        status = tr("Connected")
      } catch { status = tr("Check access and server compatibility") }
    }
  }
  func load() {
    guard let remote else { return }
    busy = true
    Task {
      defer { busy = false }
      do {
        let list = try await remote.swatches()
        if remote === self.remote { items = list }
      } catch { status = tr("Tool unavailable") }
    }
  }
  func importColor(_ item: RemoteCatalog.Swatch) {
    guard let stamp, stamp == session.state.map(SceneTarget.init), !session.busy else { return }
    session.run {
      let reply = try await session.call(
        "gateway",
        ["client": "local-swatch", "message": MadarToolRegistry.request("scene_get", args: [:])])
      guard SceneTarget(reply) == stamp,
        let key = try PlanAssistant.result(reply)["target"] as? String
      else { throw Failure(error: "stale") }
      let args: Record = [
        "target": key, "operationID": UUID().uuidString, "roughness": item.rough, "metallic": 0,
        "r": item.rgb[0], "g": item.rgb[1], "b": item.rgb[2],
      ]
      var payload: Record = [
        "client": "local-swatch", "message": MadarToolRegistry.request("material_set", args: args),
      ]
      let check = try await session.call("gateway", payload)
      guard let ticket = check.ticket else { throw Failure(error: "stale") }
      payload["ticket"] = ticket
      _ = try PlanAssistant.result(try await session.call("gateway", payload))
      status = tr("Applied · undo available")
    }
  }
}

enum CanvasImage {
  // Re-encode pixels with no inherited EXIF, GPS or Comfy workflow metadata.
  static func encode(_ image: CGImage, width: Int? = nil, height: Int? = nil) throws -> Data {
    let w = width ?? image.width
    let h =
      (height ?? 0) > 0
      ? (height ?? 1)
      : max(1, Int((Double(image.height) * Double(w) / Double(image.width)).rounded()))
    guard w > 0, h > 0, w <= 4096, h <= 4096, w * h <= 12_000_000,
      let rgb = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw Failure(error: "limit") }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let bytes = NSMutableData()
    guard let output = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithData(
        bytes as CFMutableData, UTType.png.identifier as CFString, 1, nil)
    else { throw Failure(error: "invalid") }
    CGImageDestinationAddImage(dest, output, nil)
    guard CGImageDestinationFinalize(dest), bytes.length <= 16 << 20 else {
      throw Failure(error: "limit")
    }
    return bytes as Data
  }
  static func clean(_ data: Data) throws -> Data {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? Record,
      let w = properties[kCGImagePropertyPixelWidth as String] as? Int,
      let h = properties[kCGImagePropertyPixelHeight as String] as? Int,
      w > 0, h > 0, w <= 4096, h <= 4096, w * h <= 12_000_000,
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { throw Failure(error: "limit") }
    return try encode(image)
  }
}

struct WorkflowStudio: View {
  var initialTemplate: String? = nil
  @EnvironmentObject private var session: SessionModel
  @EnvironmentObject private var models: ModelCenter
  @Environment(\.scenePhase) private var phase
  @Environment(\.dismiss) private var dismiss
  @State private var catalog = Workflow.bundled
  @State private var graph: Workflow?
  @State private var past = [Workflow]()
  @State private var future = [Workflow]()
  @State private var advanced = false
  @State private var site = ExecutionSite.local
  @State private var server = ""
  @State private var token = ""
  @State private var notice = ""
  @State private var role = "color"
  @State private var uvRepeat = 1
  @State private var source = [String: Data]()
  @State private var picking: String?
  @State private var compare = 0.5
  @State private var output: Data?
  @State private var gallery = [URL]()
  @State private var appliedTo: SceneTarget?
  @State private var share: URL?
  @State private var task: Task<Void, Never>?
  @State private var client: ComfyService?
  @State private var job: StudioJob?
  @State private var confirm = false
  @State private var forget = false
  @State private var home: URL?
  @State private var pending: Workflow?
  @State private var status = ""
  @State private var connected = ""
  @State private var digest = ""
  @State private var scale = 1.0
  @State private var panel: String?
  @State private var outlet: (String, Int)?
  @State private var original: Data?
  private var host: String { site == .cloud ? "https://cloud.comfy.org" : server }
  private var identity: String { site.rawValue + "|" + host }
  private var directory: URL {
    if let home { return home }
    let key = SHA256.hash(data: Data((session.state?.file ?? "").utf8)).map {
      String(format: "%02x", $0)
    }.joined()
    return session.base.appendingPathComponent("Studio/" + key)
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Picker("Mode", selection: $advanced) {
          Text("Quick").tag(false)
          Text("Graph").tag(true)
        }.pickerStyle(.segmented)
        Picker(
          "Workflow",
          selection: Binding(
            get: { graph?.name ?? "pass" },
            set: { value in
              if let t = catalog.first(where: { $0.name == value }) {
                replace(t)
                output = nil
              }
            })
        ) { ForEach(catalog, id: \.name) { t in Text(tr("template." + t.name)).tag(t.name) } }
        if let graph {
          if advanced { board(graph) }
          if let first = graph.inputs("5")["text"] as? String {
            TextField(
              "Prompt", text: Binding(get: { first }, set: { value in field("5", "text", value) }),
              axis: .vertical
            )
            .lineLimit(2...6).textFieldStyle(.roundedBorder)
          }
          if !graph.models.isEmpty && !(site == .local && graph.name == "upscale") {
            Text(tr("Requires") + " · " + graph.models.joined(separator: ", ")).font(.footnote)
          }
          ForEach(required(graph), id: \.self) { key in
            HStack {
              if let d = source[key], let im = UIImage(data: d) {
                Image(uiImage: im).resizable().scaledToFit().frame(width: 54, height: 54)
              }
              Button(key, systemImage: "photo") { picking = key }
              if key == "input.png" { Button("Render frame", systemImage: "camera") { frame() } }
              if key == "mask.png", let mask = source[key] {
                Button("Invert mask") { invert(mask) }
              }
            }.buttonStyle(.bordered)
          }
          Picker("Run on", selection: $site) {
            Text("On this iPhone").tag(ExecutionSite.local)
            Text("My computer").tag(ExecutionSite.privateServer)
            Text("Comfy Cloud").tag(ExecutionSite.cloud)
          }.pickerStyle(.menu)
          if site == .local && graph.name == "upscale" {
            Text("RealESRGAN · RGB ×2 · Core ML").font(.footnote)
          }
          if site == .local && !graph.local {
            Label("This graph requires a server", systemImage: "server.rack").font(.footnote)
          }
          if site != .local { connection(graph) }
          if !notice.isEmpty { Text(notice).font(.callout).accessibilityLabel(notice) }
          if let job {
            Text(
              job.host + "\n" + job.template + " · " + job.status + " · " + job.started.formatted()
            ).font(.footnote)
            if task == nil {
              if job.host == host && site == job.site {
                Button("Resume monitoring") { resume(job) }.disabled(token.isEmpty)
                Button("Cancel this job", role: .destructive) { cancelRemote(job) }.disabled(
                  token.isEmpty)
              }
              Button("Forget tracking", role: .destructive) { forget = true }
            }
          }
          if let output, let im = UIImage(data: output) { comparison(im, output) }
          if !gallery.isEmpty {
            ScrollView(.horizontal) {
              HStack {
                ForEach(gallery, id: \.self) { url in
                  Button(url.deletingPathExtension().lastPathComponent.prefix(8).description) {
                    task = Task {
                      defer { task = nil }
                      if let data = try? await Task.detached(operation: {
                        try CanvasImage.clean(Data(contentsOf: url))
                      }).value {
                        self.output = data
                        self.appliedTo = nil
                        share = url
                      }
                    }
                  }.buttonStyle(.bordered).frame(minHeight: 44)
                }
              }
            }
          }
        }
      }.padding().disabled(task != nil)
    }.navigationTitle("ComfyUI")
      .safeAreaInset(edge: .bottom) {
        HStack {
          if task != nil {
            ProgressView()
            Text(status).lineLimit(2)
            Spacer()
            Button("Stop monitoring", role: .destructive) { stop() }
          } else {
            Button("Undo", systemImage: "arrow.uturn.backward") { undo() }.disabled(past.isEmpty)
            Button("Redo", systemImage: "arrow.uturn.forward") { redo() }.disabled(future.isEmpty)
            Menu("Workflow", systemImage: "ellipsis.circle") {
              Button("Import JSON") { picking = "json" }
              Button("Save editor JSON") { exportGraph(false) }
              Button("Save API JSON") { exportGraph(true) }
              if let share { ShareLink(item: share) { Text("Share") } }
            }
            Spacer()
            Button(site == .local ? "Run" : "Review upload") {
              if let graph { prepare(graph) }
            }.buttonStyle(.borderedProminent).labelStyle(.titleAndIcon)
              .disabled(
                models.locked || graph == nil || (site == .local && graph?.local != true)
                  || (site != .local && connected != identity) || job != nil)
          }
        }.labelStyle(.iconOnly).controlSize(.large).padding(10).background(.regularMaterial)
      }
      .task {
        if home == nil { home = directory }
        graph = catalog.first
        if let saved = try? Data(contentsOf: directory.appendingPathComponent("active.json")),
          let restored = try? Workflow.load(saved, using: catalog)
        {
          graph = restored
        }
        if let initialTemplate, let selected = catalog.first(where: { $0.name == initialTemplate })
        {
          graph = selected
        }
        if let data = try? Data(contentsOf: directory.appendingPathComponent("job.json")) {
          job = try? JSONDecoder().decode(StudioJob.self, from: data)
        }
        if let ref = models.reference {
          source["input.png"] = try? await Task.detached { try CanvasImage.encode(ref) }.value
        }
        reload()
      }
      .onChange(of: identity) { _, _ in
        token = ""
        connected = ""
        notice = ""
      }
      .onChange(of: token) { _, _ in connected = "" }
      .onChange(of: phase) { _, p in if p != .active { stop() } }
      .onChange(of: session.state?.file) { _, _ in
        stop()
        dismiss()
      }
      .onDisappear { stop() }
      .fileImporter(
        isPresented: Binding(get: { picking != nil }, set: { _ in }),
        allowedContentTypes: picking == "json" ? [.json] : [.image]
      ) { result in
        let key = picking
        picking = nil
        if case .success(let url) = result, let key { ingest(url, key) }
      }
      .confirmationDialog("Forget tracking?", isPresented: $forget, titleVisibility: .visible) {
        Button("Forget tracking", role: .destructive) { clearJob() }
      } message: {
        Text("Stopped monitoring. Server may still be running.")
      }
      .confirmationDialog("Send one job?", isPresented: $confirm, titleVisibility: .visible) {
        Button("Send once") { if let pending { submit(pending) } }
        Button("Cancel", role: .cancel) { pending = nil }
      } message: {
        Text(notice)
      }
      .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } })) {
        if let panel, let graph { properties(graph, panel).presentationDetents([.medium, .large]) }
      }
  }
  @ViewBuilder func comparison(_ im: UIImage, _ data: Data) -> some View {
    ZStack(alignment: .leading) {
      Image(uiImage: im).resizable().scaledToFit()
      if let before = source["input.png"], let pic = UIImage(data: before) {
        GeometryReader { g in
          Image(uiImage: pic).resizable().scaledToFit().frame(
            width: g.size.width, height: g.size.height
          )
          .mask(alignment: .leading) { Rectangle().frame(width: g.size.width * compare) }
          Rectangle().fill(.white).frame(width: 2).offset(x: g.size.width * compare)
        }
      }
    }.clipShape(RoundedRectangle(cornerRadius: 18)).accessibilityLabel("Compare")
    if source["input.png"] != nil {
      Slider(value: $compare, in: 0...1).accessibilityLabel("Before and after")
    }
    if graph?.name == "zellige" {
      DisclosureGroup("Tile check 3 × 3") {
        VStack(spacing: 0) {
          ForEach(0..<3, id: \.self) { _ in
            HStack(spacing: 0) {
              ForEach(0..<3, id: \.self) { _ in
                Image(uiImage: im).resizable().aspectRatio(contentMode: .fit)
              }
            }
          }
        }
      }
    }
    Stepper(tr("UV scale") + " × " + String(uvRepeat), value: $uvRepeat, in: 1...32)
    Picker("Map", selection: $role) {
      ForEach(["color", "roughness", "normal", "height"], id: \.self) { Text(tr($0)).tag($0) }
    }
    Button("Add to material copy", systemImage: "cube") { apply(data) }
      .disabled(
        appliedTo == nil || appliedTo != session.state.map(SceneTarget.init)
          || session.state?.kind != "MESH")
    Button("Use as reference") { models.start(session.state, photo: im.cgImage) }
    if let share { ShareLink(item: share) { Label("Export", systemImage: "square.and.arrow.up") } }
  }
  @ViewBuilder func connection(_ g: Workflow) -> some View {
    if site == .privateServer {
      TextField("https://…", text: $server).keyboardType(.URL).textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    } else {
      Text("https://cloud.comfy.org")
    }
    SecureField("Access token", text: $token).textFieldStyle(.roundedBorder)
    HStack {
      Button("Remember") {
        do { try PrivateStore.save(token, for: identity) } catch {
          notice = tr("Keychain unavailable")
        }
      }.disabled(token.isEmpty)
      Button("Load") { token = PrivateStore.load(identity) ?? "" }
      Button("Forget") {
        try? PrivateStore.save("", for: identity)
        token = ""
      }
    }.buttonStyle(.bordered)
    Button(site == .cloud ? "Check template" : "Check server and nodes") {
      task = Task {
        defer { task = nil }
        do {
          let service = try ComfyService(site: site, address: host, token: token)
          let missing = try await service.probe(g)
          connected = missing.isEmpty ? identity : ""
          notice =
            missing.isEmpty
            ? tr(site == .cloud ? "Template valid · account untested" : "Connected")
            : missing.joined(separator: ", ")
        } catch { notice = tr("Check access and server compatibility") }
      }
    }.disabled(token.isEmpty)
  }
  func board(_ item: Workflow) -> some View {
    VStack(alignment: .leading) {
      ScrollView([.horizontal, .vertical]) {
        ZStack(alignment: .topLeading) {
          Canvas { ctx, _ in
            for id in item.ids {
              let end = item.origin(id)
              for pair in item.inputs(id).values.compactMap({ $0 as? [Any] }) {
                guard let src = pair.first as? String else { continue }
                let start = item.origin(src)
                var path = Path()
                path.move(to: CGPoint(x: start.x + 248, y: start.y + 45))
                path.addCurve(
                  to: CGPoint(x: end.x, y: end.y + 45),
                  control1: CGPoint(x: start.x + 318, y: start.y + 45),
                  control2: CGPoint(x: end.x - 70, y: end.y + 45))
                ctx.stroke(path, with: .color(.accentColor), lineWidth: 3)
              }
            }
          }
          ForEach(item.ids, id: \.self) { id in
            BoardNode(
              id: id, title: item.title(id), location: item.origin(id), scale: scale,
              selected: outlet?.0 == id, open: { panel = id }
            ) { point in
              var copy = item
              copy.position(id, point)
              replace(copy)
            }
          }
        }.frame(width: 2400, height: 1800, alignment: .topLeading).scaleEffect(
          scale, anchor: .topLeading
        )
        .frame(width: 2400 * scale, height: 1800 * scale, alignment: .topLeading)
      }.frame(height: 320).background(.quaternary, in: RoundedRectangle(cornerRadius: 16))
        .simultaneousGesture(
          MagnifyGesture().onEnded { event in
            scale = min(1.5, max(0.3, scale * event.magnification))
          })
      HStack {
        Slider(value: $scale, in: 0.3...1.5).accessibilityLabel("Zoom")
        Button("Arrange") {
          var value = item
          for (i, id) in item.ids.enumerated() {
            value.position(id, CGPoint(x: 24 + (i / 3) * 305, y: 24 + (i % 3) * 126))
          }
          replace(value)
        }
      }
      Menu("Select node") {
        ForEach(item.ids, id: \.self) { id in Button(id + " · " + item.title(id)) { panel = id } }
      }
    }
  }
  func properties(_ g: Workflow, _ id: String) -> some View {
    NavigationStack {
      Form {
        let outputs = g.layout(id)["outputs"] as? [Record] ?? []
        ForEach(outputs.indices, id: \.self) { slot in
          Button("↗ " + (outputs[slot]["type"] as? String ?? "")) {
            outlet = (id, slot)
            panel = nil
          }
        }
        ForEach(g.inputs(id).keys.sorted(), id: \.self) { key in
          if let edge = g.inputs(id)[key] as? [Any] {
            HStack {
              Text(key + " ← " + (edge.first as? String ?? ""))
              Spacer()
              Button("Disconnect") { wire(id, key, remove: true) }
            }
          } else if key == "text", let text = g.inputs(id)[key] as? String {
            TextField(
              key, text: Binding(get: { text }, set: { field(id, key, $0) }), axis: .vertical)
          } else if let range = Workflow.bounds[key],
            let value = (g.inputs(id)[key] as? NSNumber)?.doubleValue
          {
            Stepper(
              key + " · " + value.formatted(),
              value: Binding(get: { value }, set: { field(id, key, $0) }), in: range,
              step: ["strength", "cfg", "denoise"].contains(key)
                ? 0.05 : (["width", "height"].contains(key) ? 64 : 1))
          } else {
            LabeledContent(key, value: String(describing: g.inputs(id)[key] ?? ""))
          }
        }
        if let ports = g.layout(id)["inputs"] as? [Record], outlet != nil {
          ForEach(ports.indices, id: \.self) { i in
            if let field = ports[i]["name"] as? String {
              Button("↘ " + field) { wire(id, field, remove: false) }
            }
          }
        }
      }.navigationTitle(g.title(id))
        .toolbar { Button("Close") { panel = nil } }
    }
  }
  func wire(_ id: String, _ field: String, remove: Bool) {
    guard var item = graph else { return }
    do {
      try item.connect(remove ? nil : outlet?.0, slot: outlet?.1 ?? 0, to: id, field: field)
      replace(item)
      outlet = nil
    } catch { notice = tr("Incompatible ports") }
    panel = nil
  }
  func field(_ id: String, _ key: String, _ v: Any) {
    guard var value = graph else { return }
    do {
      try value.change(id, field: key, value: v)
      replace(value)
    } catch { notice = tr("error.invalid") }
  }
  func replace(_ value: Workflow) {
    if let graph { past = Array((past + [graph]).suffix(24)) }
    future = []
    graph = value
    persist()
  }
  func undo() {
    if let last = past.popLast(), let graph {
      future.append(graph)
      self.graph = last
      persist()
    }
  }
  func redo() {
    if let next = future.popLast(), let graph {
      past.append(graph)
      self.graph = next
      persist()
    }
  }
  func persist() {
    connected = ""
    outlet = nil
    appliedTo = nil
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      guard let graph else { return }
      try graph.editData().write(
        to: directory.appendingPathComponent("active.json"), options: .atomic)
    } catch { notice = tr("error.storage") }
  }
  func exportGraph(_ api: Bool) {
    guard let graph else { return }
    do {
      let data = try api ? graph.apiData() : graph.editData()
      let url = directory.appendingPathComponent(
        UUID().uuidString + (api ? ".api.json" : ".editor.json"))
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try data.write(to: url, options: .withoutOverwriting)
      share = url
    } catch { notice = tr("Check nodes and links") }
  }
  func ingest(_ url: URL, _ key: String) {
    task = Task {
      defer { task = nil }
      do {
        let bytes = try await Task.detached {
          if key == "json" {
            let scope = url.startAccessingSecurityScopedResource()
            defer { if scope { url.stopAccessingSecurityScopedResource() } }
            guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) <= 524288
            else { throw Failure(error: "limit") }
            return try Data(contentsOf: url)
          }
          return try CanvasImage.encode(Inference.photo(url))
        }.value
        if key == "json" {
          original = bytes
          try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
          try bytes.write(
            to: directory.appendingPathComponent(UUID().uuidString + ".original.json"),
            options: .withoutOverwriting)
          replace(try Workflow.load(bytes, using: catalog))
        } else {
          source[key] = bytes
          output = nil
          share = nil
        }
      } catch { notice = tr("Unknown graph or unreadable input. The active graph was kept.") }
    }
  }
  func required(_ g: Workflow) -> [String] {
    g.ids.compactMap { g.inputs($0)["image"] as? String }
  }
  func invert(_ data: Data) {
    task = Task {
      defer { task = nil }
      do {
        let value = try await Task.detached {
          guard let src = CGImageSourceCreateWithData(data as CFData, nil),
            let im = CGImageSourceCreateImageAtIndex(src, 0, nil),
            let color = CGColorSpace(name: CGColorSpace.sRGB),
            let ctx = CGContext(
              data: nil, width: im.width, height: im.height, bitsPerComponent: 8,
              bytesPerRow: im.width * 4, space: color,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue),
            let bytes = ctx.data?.assumingMemoryBound(to: UInt8.self)
          else { throw Failure(error: "invalid") }
          ctx.draw(im, in: CGRect(x: 0, y: 0, width: im.width, height: im.height))
          for index in stride(from: 0, to: im.width * im.height * 4, by: 4) {
            let red = 255 - bytes[index]
            bytes[index] = red
            bytes[index + 1] = red
            bytes[index + 2] = red
            bytes[index + 3] = 255
          }
          guard let dest = ctx.makeImage() else { throw Failure(error: "invalid") }
          return try CanvasImage.encode(dest)
        }.value
        try Task.checkCancellation()
        source["mask.png"] = value
      } catch { notice = tr("error.invalid") }
    }
  }
  func frame() {
    guard !models.locked else { return }
    models.rendering = true
    task = Task {
      defer {
        task = nil
        models.rendering = false
      }
      do {
        let shot = try await session.call("preview", ["width": 480, "samples": 2])
        guard let file = shot.output else { throw Failure(error: "render") }
        let d = try await Task.detached {
          try CanvasImage.clean(Data(contentsOf: URL(fileURLWithPath: file)))
        }.value
        try Task.checkCancellation()
        source["input.png"] = d
        output = nil
      } catch { notice = tr("error.render") }
    }
  }
  func prepare(_ item: Workflow) {
    do {
      let bytes = try item.apiData()
      digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
      guard required(item).allSatisfy({ source[$0] != nil }) else {
        notice = tr("Choose all input images")
        return
      }
      if let mask = source["mask.png"], item.name == "inpaint", let input = source["input.png"] {
        guard let a = UIImage(data: mask), let b = UIImage(data: input), a.size == b.size else {
          notice = tr("Match the mask to the input size")
          return
        }
      }
      if site == .local {
        guard item.local, let d = source["input.png"] else { return }
        let mark = session.state.map(SceneTarget.init)
        task = Task {
          defer { task = nil }
          do {
            let size = item.inputs("2")
            let im = try await Task.detached {
              guard let src = CGImageSourceCreateWithData(d as CFData, nil),
                let im = CGImageSourceCreateImageAtIndex(src, 0, nil)
              else { throw Failure(error: "invalid") }
              return im
            }.value
            let result: Data
            if item.name == "upscale" {
              guard let model = RuntimeModel.all.first(where: { $0.id == "x2" && $0.ready }) else {
                throw Failure(error: "model")
              }
              try await models.reserve("x2")
              defer { models.current = nil }
              result = try await model.upscale(im, policy: models.policy)
            } else {
              result = try await Task.detached {
                try CanvasImage.encode(
                  im, width: size["width"] as? Int, height: size["height"] as? Int)
              }.value
            }
            try Task.checkCancellation()
            try store(result, mark)
          } catch { notice = tr("error.failed") }
        }
        return
      }
      let list = required(item).map { key in key + " · " + String(source[key]?.count ?? 0) + " B" }
        .joined(separator: "\n")
      let prompts = ["5", "6"].compactMap { item.inputs($0)["text"] as? String }.joined(
        separator: "\n")
      notice = [host, list, prompts, tr("One job · unknown cost · uploads may remain on server")]
        .joined(separator: "\n")
      pending = item
      confirm = true
    } catch { notice = tr("Check nodes and links") }
  }
  func submit(_ item: Workflow) {
    guard site != .local, connected == identity, job == nil, task == nil else { return }
    let mark = session.state.map(SceneTarget.init)
    let assets = source
    status = tr("Sending")
    task = Task {
      defer { task = nil }
      do {
        let network = try ComfyService(site: site, address: host, token: token)
        client = network
        var record = try await network.submit(item, assets: assets, key: UUID().uuidString)
        record.digest = digest
        record.models = item.models
        record.frame = mark?.frame
        job = record
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(record).write(
          to: directory.appendingPathComponent("job.json"), options: .atomic)
        try await monitor(network, record, mark)
      } catch { problem(error) }
    }
  }
  func clearJob() {
    do {
      let url = directory.appendingPathComponent("job.json")
      if FileManager.default.fileExists(atPath: url.path) {
        try FileManager.default.removeItem(at: url)
      }
      job = nil
    } catch { notice = tr("error.storage") }
  }
  func cancelRemote(_ record: StudioJob) {
    guard task == nil, record.id == job?.id, host == record.host, site == record.site else {
      return
    }
    task = Task {
      defer { task = nil }
      do {
        let service = try ComfyService(site: site, address: host, token: token)
        try await service.cancel(record)
        notice = tr("Cancellation requested. Check server status.")
      } catch { notice = tr("Stopped monitoring. Server may still be running.") }
    }
  }
  func resume(_ record: StudioJob) {
    task = Task {
      defer { task = nil }
      do {
        let service = try ComfyService(site: site, address: host, token: token)
        client = service
        try await monitor(service, record, nil)
      } catch { problem(error) }
    }
  }
  func monitor(_ network: ComfyService, _ record: StudioJob, _ mark: SceneTarget?) async throws {
    status = tr("Waiting for output")
    let events = Task {
      await network.observe(record.id) { info in Task { @MainActor in status = info } }
    }
    defer {
      events.cancel()
      Task { await network.close() }
    }
    for _ in 0..<300 {
      try Task.checkCancellation()
      if let raw = try await network.poll(record) {
        let result = try await Task.detached { try CanvasImage.clean(raw) }.value
        try Task.checkCancellation()
        try store(result, mark)
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("job.json"))
        job = nil
        return
      }
      try await Task.sleep(for: .seconds(2))
    }
    throw Failure(error: "provider")
  }
  func problem(_ error: Error) {
    if error is CancellationError { return }
    let code = (error as? Failure)?.error ?? "provider"
    notice = tr(
      code == "uncertain"
        ? "Submission uncertain. Check your server before retrying."
        : code == "render" ? "Generation failed" : "Check connection and resume")
  }
  func stop() {
    task?.cancel()
    if let client { Task { await client.close() } }
    if job != nil { notice = tr("Stopped monitoring. Server may still be running.") }
  }
  func reload() {
    gallery =
      ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil))
      ?? []).filter { $0.pathExtension == "png" }.sorted {
        $0.lastPathComponent > $1.lastPathComponent
      }
  }
  func store(_ data: Data, _ mark: SceneTarget?) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent(UUID().uuidString + ".png")
    let info: Record = [
      "template": job?.template ?? graph?.name ?? "", "version": 1,
      "seed": job?.seed ?? graph?.inputs("8")["seed"] as? Int ?? 0, "job": job?.id ?? "local",
      "graph": job?.digest ?? digest, "frame": mark?.frame ?? job?.frame ?? -1,
      "models": job?.models ?? graph?.models ?? [], "fps": session.state?.fps ?? 0,
      "space": "display sRGB", "site": job?.site.rawValue ?? "local",
    ]
    try data.write(to: url, options: .withoutOverwriting)
    try JSONSerialization.data(withJSONObject: info).write(
      to: url.appendingPathExtension("json"), options: .withoutOverwriting)
    output = data
    share = url
    appliedTo = mark
    reload()
    feedback(.success)
    notice = tr("Saved in project gallery")
  }
  func apply(_ data: Data) {
    guard let mark = appliedTo, mark == session.state.map(SceneTarget.init), !models.locked else {
      return
    }
    session.run {
      let folder = session.base.appendingPathComponent("Inbox")
      let url = folder.appendingPathComponent(UUID().uuidString + ".png")
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try data.write(to: url, options: .withoutOverwriting)
      defer { try? FileManager.default.removeItem(at: url) }
      var args = mark.fields
      args["name"] = url.lastPathComponent
      args["role"] = role
      args["uvRepeat"] = uvRepeat
      _ = try await session.call("studioTexture", args)
      appliedTo = nil
      models.showing = false
      feedback(.success)
    }
  }
}

private struct BoardNode: View {
  let id, title: String
  let location: CGPoint
  let scale: Double
  let selected: Bool
  let open: () -> Void
  let move: (CGPoint) -> Void
  @GestureState private var offset = CGSize.zero
  var body: some View {
    HStack {
      Image(systemName: "line.3.horizontal").frame(width: 44, height: 64)
        .gesture(
          DragGesture().updating($offset) { v, s, _ in s = v.translation }.onEnded { v in
            move(CGPoint(x: location.x + v.translation.width, y: location.y + v.translation.height))
          })
      Button(action: open) {
        VStack(alignment: .leading) {
          Text("#" + id).font(.caption.monospaced())
          Text(verbatim: title).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.buttonStyle(.plain)
      Circle().fill(Color.accentColor).frame(width: 12, height: 12)
    }.padding(10).frame(width: 248).frame(minHeight: 90).background(
      .regularMaterial, in: RoundedRectangle(cornerRadius: 18)
    )
    .overlay {
      RoundedRectangle(cornerRadius: 18).stroke(selected ? Color.accentColor : Color.secondary)
    }
    .offset(x: location.x + offset.width, y: location.y + offset.height)
  }
}
