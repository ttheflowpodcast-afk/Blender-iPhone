import Foundation

@main struct RuntimeTest {
  static func main() async throws {
    let data = try Data(contentsOf: URL(fileURLWithPath: "Madar/Resources/RuntimeModels.json"))
    let manifest = try JSONDecoder().decode([RuntimeModel].self, from: data)
    let args = CommandLine.arguments
    precondition(manifest.count == 3 && args.count == 4)
    for (m, path) in zip(manifest, args.dropFirst()) {
      let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: tmp) }
      try m.checked(URL(fileURLWithPath: path), copyingTo: tmp)
      try m.checked(tmp)
      let cancelled = Task {
        try await Task.sleep(for: .milliseconds(30))
        try m.checked(tmp)
      }
      cancelled.cancel()
      do {
        try await cancelled.value
        fatalError()
      } catch is CancellationError {}
      let bad = tmp.appendingPathComponent(m.files[0].name)
      let handle = try FileHandle(forWritingTo: bad)
      try handle.write(contentsOf: Data(repeating: 0, count: 24))
      try handle.close()
      do {
        try m.checked(tmp)
        fatalError()
      } catch is Failure {}
      try FileManager.default.removeItem(at: tmp)
      precondition(!FileManager.default.fileExists(atPath: tmp.path))
      print("RUNTIME_SWIFT_COPY_REOPEN_REJECT_CORRUPT_DELETE_PASS", m.id)
    }
  }
}
