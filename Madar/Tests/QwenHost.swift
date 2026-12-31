import Foundation

@main struct QwenTest {
  static func main() throws {
    let file = CommandLine.arguments[1]
    let examples: [(String, Int32)] = [
      ("Add a warm rim light", 1), ("ضوء دافئ خلف المجسم", 1),
      ("زيد ضو دافي من اللور وخلي الكاميرا تقرّب بشوية فـ ٣ ثواني", 3),
      ("Move the camera closer", 2), ("لا تضف ضوءاً", 0), ("ما تزيدش الضو", 0), ("do not move", 0),
      ("maybe something", 0),
    ]
    var correct = 0
    var blocked = 0
    for (text, expected) in examples {
      let action = madar_qwen(file, text)
      precondition((0...3).contains(action))
      let checked = try? MadarToolRegistry.validated(text, proposal: action)
      if action == expected { correct += 1 }
      if action != expected && action > 0 && checked == nil { blocked += 1 }
      if let checked { precondition(action == expected && !checked.isEmpty) }
      print("QWEN_CLASS", expected, action, checked != nil)
    }
    precondition(madar_qwen(file, "") == -1)
    print("QWEN_CPU", correct, "/", examples.count, "BLOCKED", blocked)
  }
}
