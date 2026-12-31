import CoreFoundation
import Foundation

enum MadarToolRegistry {
  enum Scope: String, CaseIterable {
    case read, preview, edit, delete, save, export, render, share, studio
  }
  enum Action: String, Codable { case warm, dolly, roughness }
  struct Step: Codable, Equatable {
    var action: Action
    var amount: Double
    var json: [String: Any] { ["action": action.rawValue, "amount": amount] }
    var valid: Bool {
      switch action {
      case .warm: return (1...2000).contains(amount)
      case .dolly: return (0.1...30).contains(amount)
      case .roughness: return (0...100).contains(amount)
      }
    }
  }
  static let version = "2026-07-28"
  static let legacy = "2025-11-25"
  static let prefix = "io.modelcontextprotocol/"
  static func request(_ name: String, args: [String: Any]) -> [String: Any] {
    [
      "jsonrpc": "2.0", "id": UUID().uuidString, "method": "tools/call",
      "params": [
        "name": "madar_" + name, "arguments": args,
        "_meta": [
          prefix + "protocolVersion": version, prefix + "clientCapabilities": [String: String](),
        ],
      ],
    ]
  }
  static func wantsTile(_ text: String) -> Bool {
    let t = text.lowercased().replacingOccurrences(of: "قبل ما ", with: "قبل ")
    return t.utf8.count <= 600 && (t.contains("زليج") || t.contains("zellige"))
      && ["لا ", "ما ", "no ", "not ", "don't ", "never "].allSatisfy { !t.contains($0) }
  }
  static func validated(_ text: String, proposal: Int32) throws -> [Step] {
    let safe = try plan(text)
    guard !safe.contains(where: { $0.action == .roughness }),
      proposal == safe.reduce(Int32.zero, { $0 | ($1.action == .warm ? 1 : 2) })
    else { throw Failure(error: "unsupported") }
    return safe
  }
  static func plan(_ text: String) throws -> [Step] {
    let input = text.lowercased().map { ch in ch.wholeNumberValue.map { String($0) } ?? String(ch) }
      .joined()
      .replacingOccurrences(of: "ـ", with: "").replacingOccurrences(of: "ّ", with: "")
      .replacingOccurrences(of: "[ً-ٟ]", with: "", options: .regularExpression)
    let words = input.components(separatedBy: CharacterSet.alphanumerics.inverted).filter {
      !$0.isEmpty
    }
    func has(_ set: [String]) -> Bool { words.contains { set.contains($0) } }
    guard input.utf8.count <= 600,
      !has([
        "no", "don't", "don", "do not", "not", "never", "stop", "without", "maybe", "or", "delete",
        "remove", "away", "لا", "بدون", "ما", "بلا", "أو", "ولا", "احذف", "بعد", "تبعد", "بعيد",
        "إلغاء",
      ]), !words.contains(where: { $0.hasSuffix("ش") && $0.count > 2 })
    else { throw Failure(error: "unsupported") }
    let light = has(["ضو", "ضوء", "ضوءا", "ضوا", "إضاءة", "اضاءة", "light", "lighting", "rim"])
    let camera =
      has(["الكاميرا", "كاميرا", "camera", "الكاميرا", "والكاميرا"])
      && has(["تقرب", "تقترب", "قرب", "اقترب", "اقتراب", "closer", "push", "dolly"])
    let rough = has(["roughness", "خشونة", "الخشونة"])
    let numbers = words.compactMap(Int.init)
    guard numbers.count <= 1, !(rough && camera), !input.contains("-"), !input.contains("."),
      !input.contains("٫")
    else { throw Failure(error: "range") }
    var steps = [Step]()
    if light && has(["دافي", "دافئ", "دافئا", "دافئة", "warm"]) {
      steps.append(
        Step(action: .warm, amount: Double(!camera && !rough ? numbers.first ?? 350 : 350)))
    } else if light {
      throw Failure(error: "unsupported")
    }
    if camera { steps.append(Step(action: .dolly, amount: Double(numbers.first ?? 3))) }
    if rough, let n = numbers.first { steps.append(Step(action: .roughness, amount: Double(n))) }
    guard !steps.isEmpty, steps.allSatisfy({ $0.valid }) else {
      throw Failure(error: "unsupported")
    }
    return steps
  }
  // The only authority for a tool's schema and effect is Engine/registry.py, not the peer.
  static func shallow(_ v: Any, depth: Int = 0) -> Bool {
    guard depth <= 12 else { return false }
    if let a = v as? [Any] {
      return a.count <= 96 && a.allSatisfy { shallow($0, depth: depth + 1) }
    }
    if let o = v as? [String: Any] {
      return o.count <= 64
        && o.allSatisfy { $0.key.utf8.count <= 128 && shallow($0.value, depth: depth + 1) }
    }
    if let s = v as? String { return s.utf8.count <= 4096 }
    return v is NSNull || (v as? NSNumber)?.doubleValue.isFinite == true
  }
}

struct PhoneRequest {
  let path: String
  let headers: [String: String]
  let message: [String: Any]
  struct Reject: Error { let code: Int }
  static func parse(_ data: Data, host: String) throws -> Self? {
    let bad = Reject(code: 400)
    guard data.count <= 270336 else { throw Reject(code: 413) }
    guard let split = data.range(of: Data("\r\n\r\n".utf8)) else {
      if data.count > 8192 { throw bad }
      return nil
    }
    guard split.lowerBound <= 8192,
      let s = String(data: data[..<split.lowerBound], encoding: .ascii)
    else { throw bad }
    let lines = s.components(separatedBy: "\r\n")
    let first = lines[0].components(separatedBy: " ")
    guard first.count == 3, first[2] == "HTTP/1.1", ["/mcp", "/pair"].contains(first[1]) else {
      throw bad
    }
    var h = [String: String]()
    for row in lines.dropFirst() {
      let parts = row.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
      guard parts.count == 2, parts[0].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" })
      else { throw bad }
      let name = parts[0].lowercased()
      guard h[name] == nil else { throw bad }
      h[name] = parts[1].trimmingCharacters(in: .whitespaces)
    }
    guard h["origin"] == nil, h["host"] == host else { throw Reject(code: 403) }
    guard first[0] == "POST" else { throw Reject(code: 405) }
    guard h["transfer-encoding"] == nil, h["content-encoding"] == nil,
      h["content-type"]?.lowercased().split(separator: ";").first == "application/json",
      let length = Int(h["content-length"] ?? ""), length > 0, length <= 262144
    else { throw bad }
    let body = data[split.upperBound...]
    if body.count < length { return nil }
    guard length == body.count,
      let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
      MadarToolRegistry.shallow(json)
    else { throw bad }
    if first[1] == "/mcp" {
      let params = json["params"] as? [String: Any]
      let meta = params?["_meta"] as? [String: Any]
      let v = meta?[MadarToolRegistry.prefix + "protocolVersion"] as? String
      if let v {
        guard let method = json["method"] as? String, h["mcp-protocol-version"] == v,
          h["mcp-method"] == method
        else { throw bad }
        if ["tools/call", "resources/read", "prompts/get"].contains(method) {
          guard let name = params?[method == "resources/read" ? "uri" : "name"] as? String,
            h["mcp-name"] == name
          else { throw bad }
        }
      } else if let version = h["mcp-protocol-version"], version != MadarToolRegistry.legacy {
        throw bad
      }
    }
    return Self(path: first[1], headers: h, message: json)
  }
}
