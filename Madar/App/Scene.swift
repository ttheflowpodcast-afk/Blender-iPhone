import Foundation

struct Entity: Codable, Identifiable {
  let name: String
  let kind: String
  let hidden: Bool?
  let enabled: Bool?
  var id: String { name }
}
struct Track: Codable, Identifiable {
  var id: String { name }
  let name: String
  let frames: [Int]
}
struct MaterialInfo: Codable, Identifiable {
  var id: String { name }
  let name: String
  let rgba: [Double]
}
struct Port: Codable, Identifiable {
  var id: Int { index }
  let index: Int
  let name: String
}
struct Shader: Codable, Identifiable {
  var id: String { name }
  let name: String
  let kind: String
  let inputs, outputs: [Port]
}
struct Connection: Codable, Hashable {
  let source, target: String
  let input, output: Int
}
struct Snapshot: Codable {
  let rev, mutation, missing: Int
  let axes: [[Double]]
  let dirty: Bool
  let file, active, kind, camera, mode: String
  let frame, first, last, width, height: Int
  let fps, lens: Double
  let position, point, gate, cameraPosition: [Double]?
  let objects: [Entity]
  let mods: [Entity]?
  let materials: [MaterialInfo]
  let material: String?
  let rgba: [Double]?
  let metal, rough, energy: Double?
  let tracks: [Track]
  let nodes: [Shader]?
  let links: [Connection]?
  let activeID: Int64?
  let engines: [String: String]?
  let metalState, renderer, usedEngine, requestedDevice: String?
  let pixelAspect, renderSeconds: Double?
  let output: String?
  let rpc, ticket, scope, review: String?
  let reviewFiles: [String]?
  let projects: [String]?
  var title: String { file.isEmpty ? "Madar" : (file as NSString).lastPathComponent }
  var portrait: Bool { height > width }
}
struct Failure: Decodable, Error { let error: String }
struct Request {
  let op: String
  let rev: Int
  let values: [String: Any]
  func encode() throws -> String {
    var object = values
    object["rev"] = rev
    object["op"] = op
    let bytes = try JSONSerialization.data(withJSONObject: object)
    guard bytes.count <= 1_048_576 else { throw Failure(error: "limit") }
    return String(decoding: bytes, as: UTF8.self)
  }
}
enum MadarBridge {
  static func send(_ request: Request) throws -> UInt64 {
    let token = try request.encode().withCString { studio_send($0) }
    guard token != 0 else { throw Failure(error: "busy") }
    return token
  }
  static func read(_ token: UInt64) throws -> Snapshot? {
    let size = -studio_read(token, nil, 0)
    if size == 0 { return nil }
    guard size > 1 && size <= 1_048_577 else { throw Failure(error: "limit") }
    var bytes = [CChar](repeating: 0, count: Int(size))
    guard studio_read(token, &bytes, size) == size else { throw Failure(error: "read") }
    let data = bytes.withUnsafeBytes { Data($0.dropLast()) }
    let decoder = JSONDecoder()
    if let failure = try? decoder.decode(Failure.self, from: data) { throw failure }
    return try decoder.decode(Snapshot.self, from: data)
  }
}

enum TransformValue {
  // Convert once at the UI boundary. The engine expects metres, degrees or a factor.
  static func parse(_ text: String, tool: String, locale: Locale) -> Double? {
    var raw = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    let units: [(String, Double)]
    switch tool {
    case "move":
      units = [
        ("mm", 0.001), ("ملم", 0.001), ("مم", 0.001), ("cm", 0.01), ("سم", 0.01), ("m", 1),
        ("م", 1),
      ]
    case "rotate": units = [("rad", 180 / Double.pi), ("deg", 1), ("°", 1)]
    case "scale": units = [("%", 0.01), ("٪", 0.01), ("×", 1), ("x", 1)]
    default: return nil
    }
    var factor = 1.0
    if let (suffix, multiple) = units.first(where: { raw.hasSuffix($0.0) }) {
      raw.removeLast(suffix.count)
      raw = raw.trimmingCharacters(in: .whitespaces)
      factor = multiple
    }
    let decimal = locale.decimalSeparator ?? "."
    var number = ""
    for char in raw {
      if let digit = char.wholeNumberValue, digit < 10 {
        number += String(digit)
      } else if char == "." || char == "٫" || String(char) == decimal {
        number += "."
      } else if number.isEmpty && (char == "-" || char == "−" || char == "+") {
        number += char == "+" ? "+" : "-"
      } else {
        return nil
      }
    }
    guard let value = Double(number), value.isFinite, abs(value * factor) <= 100000,
      tool != "scale" || value > 0
    else { return nil }
    return value * factor
  }
}

enum OutputSize {
  static func ratio(_ width: Int, _ height: Int) -> String {
    var a = max(width, 1)
    var b = max(height, 1)
    while b != 0 { (a, b) = (b, a % b) }
    return "\(width/a):\(height/a)"
  }

  static func dimensions(width: Int, sourceWidth: Int, sourceHeight: Int) -> (Int, Int) {
    let half = Double(width) * Double(sourceHeight) / Double(max(1, sourceWidth)) / 2
    return (width, max(4, Int(half.rounded(.toNearestOrEven)) * 2))
  }
}

// IDs survive relaunch, remounting and /var versus /private/var aliases.
enum ProjectPath {
  static func identifier(_ file: URL, under directory: URL) throws -> String {
    let base = directory.resolvingSymlinksInPath().standardizedFileURL.pathComponents
    let full = file.resolvingSymlinksInPath().standardizedFileURL.pathComponents
    guard full.starts(with: base), full.count > base.count else { throw Failure(error: "outside") }
    let parts = full.dropFirst(base.count)
    guard parts.allSatisfy({ !$0.hasPrefix(".") && !$0.contains("\\") && !$0.contains(":") })
    else { throw Failure(error: "outside") }
    return parts.joined(separator: "/")
  }

  static func validate(_ url: URL) throws -> Int {
    let attr = try url.resourceValues(forKeys: [
      .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
    ])
    guard attr.isRegularFile == true, attr.isSymbolicLink != true,
      let size = attr.fileSize, size >= 17
    else { throw Failure(error: "incomplete") }
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    let data = try handle.read(upToCount: 17) ?? Data()
    guard data.count == 17,
      data.starts(with: "BLENDER".utf8) || data.starts(with: [0x1f, 0x8b])
        || data.starts(with: [0x28, 0xb5, 0x2f, 0xfd])
    else { throw Failure(error: "invalid") }
    return size
  }

  static func match(_ key: String, ids: [String]) -> String? {
    if ids.contains(key) { return key }
    // Match the entire managed relative path. Never infer identity from a title.
    let candidates = ids.filter { key.hasSuffix("/Madar/Projects/" + $0) }
    return candidates.count == 1 ? candidates.first : nil
  }
}
