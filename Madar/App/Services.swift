import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

// Each origin gets its own ephemeral client. Authorization never follows a redirect.
final class IsolatedSession: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
  let base: URL
  private let secret: String
  init(address: String, secret: String) throws {
    guard let url = URL(string: address), url.scheme == "https", url.host != nil, url.user == nil,
      url.password == nil, url.query == nil, url.fragment == nil, url.port != 0,
      secret.utf8.count < 4096, !secret.contains("\n"), !secret.contains("\r")
    else { throw Failure(error: "permission") }
    self.base = url
    self.secret = secret
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
  func makeSession() -> URLSession {
    let cfg = URLSessionConfiguration.ephemeral
    cfg.timeoutIntervalForRequest = 40
    cfg.timeoutIntervalForResource = 90
    cfg.httpShouldSetCookies = false
    cfg.urlCredentialStorage = nil
    cfg.urlCache = nil
    return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
  }
  func request(_ path: String, query: [URLQueryItem] = []) throws -> URLRequest {
    guard var parts = URLComponents(url: base, resolvingAgainstBaseURL: false),
      !path.contains(".."), !path.contains("\\"), !path.contains("?")
    else { throw Failure(error: "invalid") }
    if !path.isEmpty { parts.path = "/" + path }
    if !query.isEmpty { parts.queryItems = query }
    guard let url = parts.url, url.host == base.host, url.port == base.port else {
      throw Failure(error: "permission")
    }
    var req = URLRequest(url: url)
    if !secret.isEmpty { req.setValue("Bearer " + secret, forHTTPHeaderField: "Authorization") }
    return req
  }
  static func assetRequest(_ response: HTTPURLResponse) throws -> URLRequest {
    guard response.statusCode == 302, response.url?.host == "cloud.comfy.org",
      response.url?.path.hasPrefix("/api/v2/assets/") == true,
      let location = response.value(forHTTPHeaderField: "Location"), location.utf8.count <= 8192,
      let dest = URL(string: location), dest.scheme == "https", dest.user == nil,
      dest.password == nil,
      dest.port == nil || dest.port == 443, let name = dest.host?.lowercased(), name.contains("."),
      !name.hasSuffix(".local"), !name.contains(":"), name.last?.isLetter == true
    else { throw Failure(error: "permission") }
    // A fresh request intentionally has no service token, session ID, cookies or referer.
    return URLRequest(url: dest)
  }
  func load(_ req: URLRequest, limit: Int, cloudAsset: Bool = false) async throws -> (
    Data, HTTPURLResponse
  ) {
    let client = makeSession()
    defer { client.invalidateAndCancel() }
    #if os(iOS)
      let (stream, response) = try await client.bytes(for: req)
      if cloudAsset, let headers = response as? HTTPURLResponse, headers.statusCode == 302 {
        return try await load(Self.assetRequest(headers), limit: limit)
      }
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
        http.expectedContentLength <= limit
      else { throw Failure(error: "provider") }
      var data = Data()
      for try await byte in stream {
        if data.count >= limit { throw Failure(error: "limit") }
        data.append(byte)
      }
    #else
      #if os(Linux) && MADAR_SERVICE_FIXTURE
        let (data, response) = try await client.data(for: ServiceFixture.loopback(req))
      #else
        let (data, response) = try await client.data(for: req)
      #endif
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
        data.count <= limit
      else { throw Failure(error: "provider") }
    #endif
    return (data, http)
  }
  func json(_ path: String, _ value: Record? = nil, key: String? = nil) async throws -> Record {
    var req = try request(path)
    if let value {
      req.httpMethod = "POST"
      req.httpBody = try JSONSerialization.data(withJSONObject: value)
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    if let key { req.setValue(key, forHTTPHeaderField: "Idempotency-Key") }
    let (data, _) = try await load(req, limit: 8 << 20)
    guard let record = try JSONSerialization.jsonObject(with: data) as? Record else {
      throw Failure(error: "invalid")
    }
    return record
  }
}

actor RemoteCatalog {
  private let http: IsolatedSession
  private var sessionID: String?
  init(address: String, token: String) throws {
    http = try IsolatedSession(address: address, secret: token)
  }
  private func rpc(_ method: String, _ arguments: Record, notify: Bool = false) async throws
    -> Record
  {
    let id = UUID().uuidString
    var req = try http.request("")
    var msg: Record = ["jsonrpc": "2.0", "method": method, "params": arguments]
    if !notify { msg["id"] = id }
    req.httpMethod = "POST"
    req.httpBody = try JSONSerialization.data(withJSONObject: msg)
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
    if let sessionID { req.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id") }
    if method != "initialize" {
      req.setValue(MadarToolRegistry.legacy, forHTTPHeaderField: "MCP-Protocol-Version")
    }
    let (data, httpResponse) = try await http.load(req, limit: 1_048_576)
    if notify { return [:] }
    if method == "initialize", let sid = httpResponse.value(forHTTPHeaderField: "Mcp-Session-Id") {
      guard sid.utf8.count <= 256, sid.utf8.allSatisfy({ (33...126).contains($0) }) else {
        throw Failure(error: "invalid")
      }
      sessionID = sid
    }
    guard let envelope = try JSONSerialization.jsonObject(with: data) as? Record,
      envelope["jsonrpc"] as? String == "2.0", envelope["id"] as? String == id,
      let result = envelope["result"] as? Record, MadarToolRegistry.shallow(result)
    else { throw Failure(error: "provider") }
    return result
  }
  func describe() async throws -> [String: [String]] {
    let res = try await rpc(
      "initialize",
      [
        "protocolVersion": MadarToolRegistry.legacy,
        "clientInfo": ["name": "Madar", "version": "2.0.2"], "capabilities": Record(),
      ])
    guard res["protocolVersion"] as? String == MadarToolRegistry.legacy,
      let caps = res["capabilities"] as? Record
    else { throw Failure(error: "unsupported") }
    _ = try await rpc("notifications/initialized", [:], notify: true)
    var result = [String: [String]]()
    for area in ["tools", "resources", "prompts"] where caps[area] != nil {
      var params = Record()
      for _ in 0..<4 {
        let page = try await rpc(area + "/list", params)
        guard let rows = page[area] as? [Record] else { throw Failure(error: "invalid") }
        result[area, default: []].append(contentsOf: rows.compactMap { $0["name"] as? String })
        guard let cursor = page["nextCursor"] as? String else { break }
        params["cursor"] = cursor
      }
    }
    return result
  }
  struct Swatch: Identifiable, Sendable {
    let id: String
    let rgb: [Double]
    let rough: Double
  }
  func swatches() async throws -> [Swatch] {
    let res = try await rpc("tools/call", ["name": "materials_list", "arguments": Record()])
    guard let data = res["structuredContent"] as? Record, let rows = data["materials"] as? [Record]
    else { throw Failure(error: "invalid") }
    return rows.prefix(50).compactMap { row in
      guard let label = row["name"] as? String, label.count <= 64,
        let rgb = row["rgb"] as? [Double],
        rgb.count == 3, rgb.allSatisfy({ (0...1).contains($0) }),
        let rough = row["roughness"] as? Double, (0...1).contains(rough)
      else { return nil }
      return Swatch(id: label, rgb: rgb, rough: rough)
    }
  }
}

enum ExecutionSite: String, CaseIterable, Codable { case local, privateServer, cloud }
struct StudioJob: Codable, Identifiable {
  let id: String
  let host: String
  let site: ExecutionSite
  let template: String
  let started: Date
  let seed: Int?
  var status: String
  var digest: String?
  var models: [String]?
  var frame: Int?
}
actor ComfyService {
  let site: ExecutionSite
  private let http: IsolatedSession
  private let clientID = UUID().uuidString
  private var socket: URLSessionWebSocketTask?
  private var socketSession: URLSession?
  init(site: ExecutionSite, address: String, token: String) throws {
    guard site != .local, !token.isEmpty else { throw Failure(error: "permission") }
    let base = try IsolatedSession(
      address: site == .cloud ? "https://cloud.comfy.org" : address, secret: token)
    guard base.base.path.isEmpty || base.base.path == "/" else { throw Failure(error: "invalid") }
    self.site = site
    http = base
  }
  func probe(_ item: Workflow) async throws -> [String] {
    try item.validate()
    if site == .cloud { return [] }
    _ = try await http.json("system_stats")
    let defs = try await http.json("object_info")
    var missing = [String]()
    for id in item.ids {
      guard let desc = defs[item.title(id)] as? Record, let input = desc["input"] as? Record,
        let required = input["required"] as? Record
      else {
        missing.append(item.title(id))
        continue
      }
      let params = item.inputs(id)
      for key in required.keys where params[key] == nil { missing.append(id + "." + key) }
      for key in ["ckpt_name", "model_name", "control_net_name"] {
        if let model = params[key] as? String {
          let list = (required[key] as? [Any])?.first as? [String] ?? []
          if !list.contains(model) { missing.append(model) }
        }
      }
    }
    return missing
  }
  private func upload(_ data: Data) async throws -> Any {
    let cloud = site == .cloud
    guard data.count <= 12 << 20 else { throw Failure(error: "limit") }
    let name = UUID().uuidString + ".png"
    let boundary = UUID().uuidString
    var body = Data()
    if cloud {
      for (field, value) in [("content_type", "image/png"), ("file_path", name)] {
        body.append(
          Data(
            "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"\r\n\r\n\(value)\r\n"
              .utf8))
      }
    }
    let field = cloud ? "file" : "image"
    body.append(
      Data(
        "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; filename=\"\(name)\"\r\nContent-Type: image/png\r\n\r\n"
          .utf8))
    body.append(data)
    body.append(Data("\r\n--\(boundary)--\r\n".utf8))
    var req = try http.request(cloud ? "api/v2/assets" : "upload/image")
    req.httpMethod = "POST"
    req.httpBody = body
    req.setValue("multipart/form-data; boundary=" + boundary, forHTTPHeaderField: "Content-Type")
    let (bytes, _) = try await http.load(req, limit: 131072)
    guard let res = try JSONSerialization.jsonObject(with: bytes) as? Record else {
      throw Failure(error: "provider")
    }
    if cloud {
      guard let id = res["id"] as? String, UUID(uuidString: id) != nil else {
        throw Failure(error: "invalid")
      }
      return ["__type": "core/ASSET", "info": ["id": id]] as Record
    }
    guard let file = res["name"] as? String, !file.contains("/"), !file.contains(".."),
      !file.contains("\\"),
      (res["subfolder"] as? String ?? "").isEmpty
    else { throw Failure(error: "invalid") }
    return file
  }
  func submit(_ item: Workflow, assets: [String: Data], key: String) async throws -> StudioJob {
    try item.validate()
    let cloud = site == .cloud
    var graph = item.graph
    for id in item.ids where ["LoadImage", "LoadImageMask"].contains(item.title(id)) {
      try Task.checkCancellation()
      var args = item.inputs(id)
      guard let alias = args["image"] as? String, let file = assets[alias] else {
        throw Failure(error: "missingFile")
      }
      args["image"] = try await upload(file)
      graph[id]?["inputs"] = args
    }
    try Task.checkCancellation()
    if !cloud {
      var req = try http.request("ws", query: [URLQueryItem(name: "clientId", value: clientID)])
      guard var url = URLComponents(url: req.url!, resolvingAgainstBaseURL: false) else {
        throw Failure(error: "invalid")
      }
      url.scheme = "wss"
      req.url = url.url
      let session = http.makeSession()
      let task = session.webSocketTask(with: req)
      task.maximumMessageSize = 1_048_576
      socket = task
      socketSession = session
      task.resume()
    }
    let reply: Record
    do {
      if cloud {
        reply = try await http.json("api/v2/jobs", ["workflow": graph], key: key)
      } else {
        reply = try await http.json("prompt", ["client_id": clientID, "prompt": graph])
      }
    } catch {
      close()
      throw Failure(error: "uncertain")
    }
    guard let id = reply[cloud ? "id" : "prompt_id"] as? String, UUID(uuidString: id) != nil else {
      close()
      throw Failure(error: "uncertain")
    }
    return StudioJob(
      id: id, host: http.base.absoluteString, site: site, template: item.name, started: Date(),
      seed: item.inputs("8")["seed"] as? Int, status: "queued")
  }
  func observe(_ id: String, update: @escaping @Sendable (String) -> Void) async {
    guard let socket else { return }
    while !Task.isCancelled {
      do {
        guard case let .string(line) = try await socket.receive(),
          let object = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? Record,
          let kind = object["type"] as? String, let attrs = object["data"] as? Record,
          attrs["prompt_id"] as? String == id
        else { continue }
        if kind == "progress", let value = attrs["value"] as? Int, let total = attrs["max"] as? Int
        {
          update("Node " + String(value) + " / " + String(total))
        } else if [
          "execution_cached", "execution_success", "execution_error", "execution_interrupted",
        ].contains(kind) {
          update(kind)
        }
      } catch { return }
    }
  }
  func close() {
    socket?.cancel(with: .normalClosure, reason: nil)
    socket = nil
    socketSession?.invalidateAndCancel()
    socketSession = nil
  }
  func cancel(_ job: StudioJob) async throws {
    guard job.site == site, job.host == http.base.absoluteString, UUID(uuidString: job.id) != nil
    else { throw Failure(error: "stale") }
    close()
    var req: URLRequest
    if site == .cloud {
      req = try http.request("api/v2/jobs/" + job.id + "/cancel")
    } else {
      let q = try await http.json("queue")
      guard let pending = q["queue_pending"] as? [[Any]],
        pending.contains(where: { $0.count > 1 && $0[1] as? String == job.id })
      else { throw Failure(error: "busy") }
      req = try http.request("queue")
      req.httpBody = try JSONSerialization.data(withJSONObject: ["delete": [job.id]])
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    req.httpMethod = "POST"
    _ = try await http.load(req, limit: 1 << 20)
    // Never interrupt a running job or empty a shared queue.
  }
  func poll(_ job: StudioJob) async throws -> Data? {
    guard job.site == site, job.host == http.base.absoluteString, UUID(uuidString: job.id) != nil
    else { throw Failure(error: "stale") }
    let req: URLRequest
    if site == .cloud {
      let doc = try await http.json("api/v2/jobs/" + job.id)
      guard let status = doc["status"] as? String else { throw Failure(error: "provider") }
      if ["running", "queued", "canceling"].contains(status) { return nil }
      guard status == "succeeded", let outputs = doc["outputs"] as? [Record],
        let id = outputs.first(where: {
          ($0["content_type"] as? String)?.hasPrefix("image/") == true
        })?["id"] as? String,
        UUID(uuidString: id) != nil
      else { throw Failure(error: "render") }
      req = try http.request("api/v2/assets/" + id + "/content")
    } else {
      let doc = try await http.json("history/" + job.id)
      guard let entry = doc[job.id] as? Record else { return nil }
      guard let status = entry["status"] as? Record, status["completed"] as? Bool == true,
        let outputs = entry["outputs"] as? Record, let sink = outputs["10"] as? Record,
        let list = sink["images"] as? [Record], let first = list.first,
        first["type"] as? String == "output",
        let file = first["filename"] as? String, !file.contains(".."), !file.contains("/"),
        !file.contains("\\"),
        let sub = first["subfolder"] as? String, !sub.contains(".."), !sub.hasPrefix("/"),
        !sub.contains("\\")
      else { throw Failure(error: "render") }
      req = try http.request(
        "view",
        query: [
          URLQueryItem(name: "filename", value: file), URLQueryItem(name: "subfolder", value: sub),
          URLQueryItem(name: "type", value: "output"),
        ])
    }
    return try await http.load(req, limit: 16 << 20, cloudAsset: site == .cloud).0
  }
}
