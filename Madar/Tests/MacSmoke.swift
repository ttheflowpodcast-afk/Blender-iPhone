#if os(macOS)
import Foundation
import ImageIO

struct Failure: Error { let error: String }

// Intel Mac builds of Swift lack native Float16. Read the same IEEE 754 bits through Clang.
// This hosted check does not measure iOS memory pressure or accelerators.
#if arch(x86_64)
struct Float16 { let bits: UInt16 }
extension Float { init(_ value: Float16) { self = halfToFloat(value.bits) } }
#endif
func os_proc_available_memory() -> Int { Int(ProcessInfo.processInfo.physicalMemory) }

@main struct MacSmoke {
  static func main() async throws {
    guard ProcessInfo.processInfo.environment["MADAR_RUN_ENV"] == "github-hosted" else {
      throw Failure(error: "disposable Mac only")
    }
    let entries = CatalogModel.catalog
    let disk = ModelStorage.shared
    let installing = CommandLine.arguments.last == "install"
    let fm = FileManager.default
    precondition(entries.count == 3 && MemoryLayout<Float16>.size == 2)
    if installing {
      precondition(!fm.fileExists(atPath: disk.root.path))
      try disk.setup()
    }
    let photo = try Inference.photo(Bundle.main.url(forResource: "Kora", withExtension: "png")!)
    let engine = Inference()
    for e in entries {
      if installing {
        let file = disk.file(e.id + ".transfer")
        let ok: Bool = await withCheckedContinuation { c in
          let download = ModelTransfer(e, file: file, progress: { _, _ in },
                                       finish: { ok, _ in c.resume(returning: ok) })
          let client = URLSession(configuration: .ephemeral, delegate: download, delegateQueue: nil)
          client.downloadTask(with: e.sourceURL).resume()
        }
        guard ok else { throw Failure(error: "transfer " + e.id) }
        let item = try await engine.install(e, input: file, local: false, policy: .cpu)
        try fm.removeItem(at: file)
        print("MADAR_INSTALL_PASS", e.id, item.bytes)
      }
      precondition(disk.versions(e).count == 1)
      let (output, _) = try await engine.run(e, photo: photo, policy: .cpu, benchmark: false)
      if e.task == "tags" {
        precondition(output.tags.count == 5)
        print("MADAR_TAGS", output.tags[0])
      } else {
        let low = output.values.min()!
        let high = output.values.max()!
        precondition(high > low)
        let png = try output.png(invert: false, low: 0, high: 1, category: 0, feather: false)
        let src = CGImageSourceCreateWithData(png as CFData, nil)!
        let image = CGImageSourceCreateImageAtIndex(src, 0, nil)!
        precondition(image.width == output.width && image.height == output.height && image.bitsPerComponent == 16)
        print("MADAR_PNG16", e.id, output.width, output.height, low, high, png.count)
      }
      print("MADAR_COREML_PASS", e.id, installing ? "install" : "reopen")
      await engine.release()
    }
  }
}
#endif
