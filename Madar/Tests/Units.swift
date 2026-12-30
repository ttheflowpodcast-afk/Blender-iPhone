import Foundation

@main
struct UnitTests {
  static func main() {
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
