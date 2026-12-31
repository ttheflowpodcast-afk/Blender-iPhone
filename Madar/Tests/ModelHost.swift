import Foundation
import FoundationNetworking

@main struct Host {
  @MainActor static var retainedSessions = [URLSession]()
  static func main() async throws {
    let path = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let entries = try CatalogModel.read(URL(fileURLWithPath: "Madar/Resources/Models.json"))
    let fm = FileManager.default
    let storage = ModelStorage(root: path.appendingPathComponent(UUID().uuidString))
    try storage.setup()
    defer { try? fm.removeItem(at: storage.root) }
    precondition(entries.count == 4)
    for e in entries {
      let file = path.appendingPathComponent(e.sourceURL.lastPathComponent)
      precondition(!e.permits(e.sourceURL, bytes: e.byteCount, mime: "text/html"))
      precondition(!e.permits(e.sourceURL, bytes: e.byteCount - 1, mime: "application/zip"))
      precondition(!e.permits(e.licenseURL, bytes: e.byteCount, mime: "application/zip"))
      if CommandLine.arguments.contains("--network") {
        let fresh = storage.file(e.id + ".transfer")
        let ok: Bool = await withCheckedContinuation { continuation in
          let delegate = ModelTransfer(
            e, file: fresh, progress: { _, _ in },
            finish: { ok, _ in continuation.resume(returning: ok) })
          let config = URLSessionConfiguration.ephemeral
          let client = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
          retainedSessions.append(client)
          client.downloadTask(with: e.sourceURL).resume()
        }
        guard ok else { throw Failure(error: "download") }
        try PinnedModel.check(fresh, size: e.byteCount, sha: e.sha256)
        print("SWIFT_TRANSFER_PASS", e.id, e.byteCount)
      }
      let folder = UUID().uuidString
      let source = storage.file(folder + "/" + e.localName)
      try fm.createDirectory(at: storage.file(folder), withIntermediateDirectories: true)
      try PinnedModel.stage(file, to: source, model: e)
      let copied = storage.file("offline-" + e.localName)
      try PinnedModel.stage(source, to: copied, model: e)
      try fm.removeItem(at: copied)
      let invalid = storage.file(e.id + ".bad")
      try fm.copyItem(at: file, to: invalid)
      let stream = try FileHandle(forWritingTo: invalid)
      try stream.write(contentsOf: Data([0x76, 0x12, 0x95]))
      try stream.close()
      do {
        try PinnedModel.check(invalid, size: e.byteCount, sha: e.sha256)
        fatalError()
      } catch let failure as Failure { precondition(failure.error == "hash") }
      try Data("invalid".utf8).write(to: invalid)
      do {
        try PinnedModel.check(invalid, size: e.byteCount, sha: e.sha256)
        fatalError()
      } catch let failure as Failure { precondition(failure.error == "model") }
      // File-system fixture for the atomic pointer, never used for inference.
      let stub = storage.file(folder + "/Model.mlmodelc")
      try fm.createDirectory(at: stub, withIntermediateDirectories: true)
      let first = Installation(
        key: e.key, folder: folder, system: "host", tested: Date(), local: true, bytes: 0)
      try storage.activate([first], model: e)
      let next = UUID().uuidString
      let second = Installation(
        key: e.key, folder: next, system: "host", tested: Date(), local: true, bytes: 0)
      // A failed update or abrupt stop must not replace the good version.
      do {
        try storage.activate([second, first], model: e)
        fatalError()
      } catch let failure as Failure { precondition(failure.error == "model") }
      precondition(storage.versions(e).first?.folder == folder)
      try fm.createDirectory(at: storage.file(next), withIntermediateDirectories: true)
      try Data().write(to: storage.file(next + "/.staging"))
      storage.clean(entries)
      precondition(!fm.fileExists(atPath: storage.file(next).path))
      precondition(storage.versions(e).first?.folder == folder)
      try fm.createDirectory(
        at: storage.file(next + "/Model.mlmodelc"), withIntermediateDirectories: true)
      try storage.activate([second, first], model: e)
      let cold = ModelStorage(root: storage.root)
      precondition(cold.versions(e).first?.folder == next)
      try cold.activate([first, second], model: e)
      precondition(cold.versions(e).first?.folder == folder)
      try cold.activate([], model: e)
      precondition(!fm.fileExists(atPath: stub.path) && fm.fileExists(atPath: file.path))
      print("PINNED_OFFLINE_COPY_REJECT_BAD_UPDATE_ROLLBACK_PASS", e.id)
    }
  }
}
