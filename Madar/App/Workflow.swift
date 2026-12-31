import CoreFoundation
import Foundation

typealias Record = [String: Any]

struct Workflow {
  var template: Record
  var graph: [String: Record]
  var editor: Record
  var name: String { template["id"] as? String ?? "" }
  var ids: [String] { graph.keys.sorted { (Int($0) ?? 0) < (Int($1) ?? 0) } }
  var nodes: [Record] { editor["nodes"] as? [Record] ?? [] }
  var models: [String] { template["models"] as? [String] ?? [] }
  var local: Bool {
    ["pass", "resize", "sequence"].contains(name)
      || (name == "upscale"
        && RuntimeModel.all.contains(where: { $0.id == "x2" && $0.ready && $0.supported }))
  }
  static func all(_ data: Data) throws -> [Self] {
    guard let rows = try JSONSerialization.jsonObject(with: data) as? [Record] else {
      throw Failure(error: "invalid")
    }
    return try rows.map { row in
      guard let graph = row["api"] as? [String: Record], let editor = row["editor"] as? Record
      else { throw Failure(error: "invalid") }
      return Self(template: row, graph: graph, editor: editor)
    }
  }
  static var bundled: [Self] {
    guard let url = Bundle.main.url(forResource: "Workflows", withExtension: "json"),
      let data = try? Data(contentsOf: url)
    else { return [] }
    return (try? all(data)) ?? []
  }
  func inputs(_ id: String) -> Record { graph[id]?["inputs"] as? Record ?? [:] }
  func title(_ id: String) -> String { graph[id]?["class_type"] as? String ?? "?" }
  func layout(_ id: String) -> Record { nodes.first { ($0["id"] as? Int) == Int(id) } ?? [:] }
  func origin(_ id: String) -> CGPoint {
    guard let p = layout(id)["pos"] as? [Double], p.count == 2 else { return .zero }
    return CGPoint(x: p[0], y: p[1])
  }
  mutating func position(_ id: String, _ point: CGPoint) {
    var rows = nodes
    if let index = rows.firstIndex(where: { ($0["id"] as? Int) == Int(id) }) {
      rows[index]["pos"] = [Double(max(0, min(point.x, 5000))), Double(max(0, min(point.y, 5000)))]
      editor["nodes"] = rows
    }
  }
  func apiData() throws -> Data {
    try validate()
    return try JSONSerialization.data(
      withJSONObject: graph, options: [.sortedKeys, .prettyPrinted])
  }
  func editData() throws -> Data {
    try JSONSerialization.data(withJSONObject: editor, options: [.sortedKeys, .prettyPrinted])
  }
  mutating func change(_ id: String, field: String, value: Any) throws {
    guard let fields = template["fields"] as? [String: Int], let wi = fields[id + "." + field],
      let i = nodes.firstIndex(where: { ($0["id"] as? Int) == Int(id) }),
      var widgets = nodes[i]["widgets_values"] as? [Any], widgets.indices.contains(wi)
    else { throw Failure(error: "unsupported") }
    var rows = nodes
    var args = inputs(id)
    args[field] = value
    widgets[wi] = value
    rows[i]["widgets_values"] = widgets
    graph[id]?["inputs"] = args
    editor["nodes"] = rows
  }
  mutating func connect(_ source: String?, slot: Int, to target: String, field: String) throws {
    var rows = nodes
    guard let ti = rows.firstIndex(where: { ($0["id"] as? Int) == Int(target) }),
      var ins = rows[ti]["inputs"] as? [Record],
      let pi = ins.firstIndex(where: { $0["name"] as? String == field }),
      let kind = ins[pi]["type"] as? String
    else { throw Failure(error: "invalid") }
    var edges = editor["links"] as? [[Any]] ?? []
    var args = inputs(target)
    if let old = ins[pi]["link"] as? Int {
      edges.removeAll { ($0.first as? Int) == old }
      for i in rows.indices {
        var ports = rows[i]["outputs"] as? [Record] ?? []
        for j in ports.indices {
          ports[j]["links"] = (ports[j]["links"] as? [Int] ?? []).filter { $0 != old }
        }
        rows[i]["outputs"] = ports
      }
    }
    if let source {
      guard source != target,
        let si = rows.firstIndex(where: { ($0["id"] as? Int) == Int(source) }),
        var ports = rows[si]["outputs"] as? [Record], ports.indices.contains(slot),
        ports[slot]["type"] as? String == kind,
        let from = Int(source), let to = Int(target)
      else { throw Failure(error: "invalid") }
      guard let last = editor["last_link_id"] as? Int, (0...100000).contains(last) else {
        throw Failure(error: "limit")
      }
      let next = last + 1
      editor["last_link_id"] = next
      edges.append([next, from, slot, to, pi, kind])
      ins[pi]["link"] = next
      ports[slot]["links"] = (ports[slot]["links"] as? [Int] ?? []) + [next]
      rows[si]["outputs"] = ports
      args[field] = [source, slot] as [Any]
    } else {
      ins[pi]["link"] = NSNull()
      args[field] = nil
    }
    rows[ti]["inputs"] = ins
    editor["nodes"] = rows
    editor["links"] = edges
    graph[target]?["inputs"] = args
  }
  func validate() throws {
    // Descriptors are installed with the signed application, never supplied by imports.
    guard let base = template["api"] as? [String: Record],
      let ports = template["ports"] as? [String: String],
      let trusted = template["editor"] as? Record, let layouts = trusted["nodes"] as? [Record],
      Set(base.keys) == Set(graph.keys), graph.count <= 32
    else { throw Failure(error: "unsupported") }
    var visiting = Set<String>()
    var done = Set<String>()
    func check(_ id: String) throws {
      if done.contains(id) { return }
      guard visiting.insert(id).inserted, let original = base[id],
        title(id) == original["class_type"] as? String,
        let required = original["inputs"] as? Record, Set(inputs(id).keys) == Set(required.keys)
      else { throw Failure(error: "invalid") }
      for (field, v) in inputs(id) {
        if let expected = ports[id + "." + field] {
          guard let pair = v as? [Any], pair.count == 2, let src = pair[0] as? String,
            let index = pair[1] as? Int,
            let outs = layouts.first(where: { ($0["id"] as? Int) == Int(src) })?["outputs"]
              as? [Record],
            outs.indices.contains(index), outs[index]["type"] as? String == expected
          else { throw Failure(error: "invalid") }
          try check(src)
        } else if field == "text" {
          guard let t = v as? String, t.utf8.count <= 1200 else { throw Failure(error: "limit") }
        } else if let range = Self.bounds[field] {
          guard let num = v as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID() else {
            throw Failure(error: "range")
          }
          let d = num.doubleValue
          guard range.contains(d),
            field != "height" || d >= 64 || (title(id) == "ImageScale" && d == 0),
            ["denoise", "strength", "cfg"].contains(field) || d.rounded() == d
          else { throw Failure(error: "range") }
        } else {
          guard let original = required[field] as? NSObject, original.isEqual(v) else {
            throw Failure(error: "unsupported")
          }
        }
      }
      visiting.remove(id)
      done.insert(id)
    }
    try check("10")
    guard done.count == graph.count else { throw Failure(error: "invalid") }
  }
  static let bounds: [String: ClosedRange<Double>] = [
    "seed": 0...2_147_483_647, "steps": 1...40, "cfg": 1...15, "denoise": 0...1, "strength": 0...1,
    "width": 64...1024, "height": 0...1024,
  ]
  static func load(_ bytes: Data, using catalog: [Self]) throws -> Self {
    guard bytes.count <= 524288, let obj = try JSONSerialization.jsonObject(with: bytes) as? Record
    else { throw Failure(error: "invalid") }
    let editorNodes = obj["nodes"] as? [Record]
    let preferred = (obj["extra"] as? Record)?["madarTemplate"] as? String
    for var item in catalog.filter({ preferred == nil || preferred == $0.name }) {
      if let rows = editorNodes {
        guard rows.count == item.graph.count,
          rows.allSatisfy({ row in
            guard let id = row["id"] as? Int, let name = row["type"] as? String else {
              return false
            }
            return item.title(String(id)) == name
          }), Set(rows.compactMap { $0["id"] as? Int }).count == rows.count
        else { continue }
        guard let edges = obj["links"] as? [[Any]], edges.count < 128,
          let last = obj["last_link_id"] as? Int, (0...100000).contains(last),
          edges.count == (item.template["ports"] as? [String: String])?.count,
          Set(edges.compactMap { $0.first as? Int }).count == edges.count,
          edges.allSatisfy({ e in e.count == 6 && (0...last).contains(e[0] as? Int ?? -1) })
        else { throw Failure(error: "invalid") }
        for row in rows {
          guard let id = row["id"] as? Int, let fields = item.template["fields"] as? [String: Int],
            let widgets = row["widgets_values"] as? [Any], let ports = row["inputs"] as? [Record],
            let pos = row["pos"] as? [Double], pos.count == 2, pos.allSatisfy({ abs($0) < 10000 })
          else { throw Failure(error: "invalid") }
          let key = String(id)
          var args = item.inputs(key)
          for (name, position) in fields where name.hasPrefix(key + ".") {
            guard widgets.indices.contains(position) else { throw Failure(error: "invalid") }
            args[String(name.dropFirst(key.count + 1))] = widgets[position]
          }
          let links = item.template["ports"] as? [String: String] ?? [:]
          for port in links.keys where port.hasPrefix(key + ".") {
            let field = String(port.dropFirst(key.count + 1))
            guard let index = ports.firstIndex(where: { $0["name"] as? String == field }),
              let link = ports[index]["link"] as? Int,
              let edge = edges.first(where: { $0.first as? Int == link }), edge.count == 6,
              let from = edge[1] as? Int, let slot = edge[2] as? Int, edge[3] as? Int == id,
              edge[4] as? Int == index
            else { throw Failure(error: "invalid") }
            args[field] = [String(from), slot] as [Any]
          }
          item.graph[key]?["inputs"] = args
        }
        item.editor = obj
      } else {
        guard let incoming = obj as? [String: Record], Set(incoming.keys) == Set(item.ids),
          incoming.allSatisfy({ $0.value["class_type"] as? String == item.title($0.key) })
        else { continue }
        for (id, record) in incoming {
          guard let args = record["inputs"] as? Record, Set(args.keys) == Set(item.inputs(id).keys)
          else { throw Failure(error: "invalid") }
          for (field, value) in args {
            if let edge = value as? [Any], edge.count == 2, let from = edge[0] as? String,
              let slot = edge[1] as? Int
            {
              try item.connect(from, slot: slot, to: id, field: field)
            } else {
              try item.change(id, field: field, value: value)
            }
          }
        }
      }
      try item.validate()
      return item
    }
    throw Failure(error: "unsupported")
  }
}
