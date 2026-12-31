import Foundation

@main struct GraphTest {
  static func main() throws {
    let items = try Workflow.all(
      Data(contentsOf: URL(fileURLWithPath: "Madar/Resources/Workflows.json")))
    for item in items {
      try item.validate()
      let api = try item.apiData()
      for bytes in [api, try item.editData()] {
        let restored = try Workflow.load(bytes, using: [item])
        let roundtrip = try restored.apiData()
        precondition(roundtrip == api)
      }
      print("WORKFLOW_ROUNDTRIP_PASS", item.name)
    }
    var item = items[0]
    try item.connect(nil, slot: 0, to: "10", field: "images")
    precondition((try? item.apiData()) == nil)
    try item.connect("1", slot: 0, to: "10", field: "images")
    try item.validate()
    item.graph["1"]?["class_type"] = "InstallAnything"
    precondition((try? item.apiData()) == nil)
    var size = items[1]
    try size.change("2", field: "width", value: true)
    precondition((try? size.apiData()) == nil)
    size.editor["last_link_id"] = Int.max
    precondition((try? size.connect("1", slot: 0, to: "2", field: "image")) == nil)
    let unknown = Data(repeating: 0, count: 524289)
    precondition((try? Workflow.load(unknown, using: items)) == nil)
    print("GRAPH_DENY_PASS")
  }
}
