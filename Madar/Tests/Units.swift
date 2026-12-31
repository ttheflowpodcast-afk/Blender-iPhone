import Foundation

@main
struct UnitTests {
  static func main() throws {
    let fm = FileManager.default
    let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: base) }
    let moved = base.appendingPathComponent(
      "Documents/Data/Application/guest/Documents/Madar/Projects")
    let alias = base.appendingPathComponent("linked")
    try fm.createDirectory(at: moved, withIntermediateDirectories: true)
    try fm.createSymbolicLink(at: alias, withDestinationURL: moved)
    let ids = ["a/ملف تجريبي.BLEND", "b/ملف تجريبي.BLEND"]
    for id in ids {
      let file = moved.appendingPathComponent(id)
      try fm.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data("BLENDER17-01v0502".utf8).write(to: file)
      let relative = try ProjectPath.identifier(file, under: alias)
      let size = try ProjectPath.validate(file)
      precondition(relative == id && size == 17)
      precondition(ProjectPath.match("/old/Documents/Madar/Projects/" + id, ids: ids) == id)
    }
    precondition(ProjectPath.match("ملف تجريبي.BLEND", ids: ids) == nil)
    precondition((try? ProjectPath.identifier(base, under: moved)) == nil)
    print("ROOT_ALIAS_AND_ID_PASS")
    let ar = Locale(identifier: "ar_EG")
    let en = Locale(identifier: "en_US")
    precondition(TransformValue.parse("١٠٠ سم", tool: "move", locale: ar) == 1)
    precondition(TransformValue.parse("−١٫٢٥ م", tool: "move", locale: ar) == -1.25)
    precondition(TransformValue.parse("1000mm", tool: "move", locale: en) == 1)
    precondition(TransformValue.parse("200%", tool: "scale", locale: en) == 2)
    precondition(TransformValue.parse("١٨٠°", tool: "rotate", locale: ar) == 180)
    precondition(TransformValue.parse("2cm", tool: "rotate", locale: en) == nil)
    precondition(TransformValue.parse("1.2.3", tool: "move", locale: ar) == nil)
    precondition(TransformValue.parse("-0.4", tool: "scale", locale: ar) == nil)
    precondition(OutputSize.ratio(900, 1000) == "9:10")
    precondition(OutputSize.ratio(1080, 1920) == "9:16")
    precondition(
      OutputSize.dimensions(width: 1080, sourceWidth: 900, sourceHeight: 1000) == (1080, 1200))
    precondition(
      OutputSize.dimensions(width: 1080, sourceWidth: 1080, sourceHeight: 1920) == (1080, 1920))
    precondition(
      OutputSize.dimensions(width: 1280, sourceWidth: 1920, sourceHeight: 1080) == (1280, 720))
    print("UNITS_PASS")
  }
}
