import Foundation

#if canImport(CryptoKit)
  import CryptoKit
  import Compression
#endif

struct CatalogModel: Identifiable, Decodable, Sendable {
  struct Part: Decodable, Sendable {
    let name, sha256: String
    let offset, length, expanded, method: Int
  }
  let id, version, task, license, sha256, format, output: String
  let sourceURL, licenseURL: URL
  let byteCount, width, height, adapterVersion, minOS: Int
  let parts: [Part]
  let labels: [String]
  var key: String { id + "-" + version + "-" + String(sha256.prefix(12)) }
  var unpacked: Int { max(byteCount, parts.reduce(0) { $0 + $1.expanded }) }
  var budget: Int { byteCount + 5 * unpacked + (128 << 20) }
  var input: String { "\(width) × \(height) RGB" }
  var localName: String { parts.isEmpty ? "Source.mlmodel" : "Source.mlpackage" }
  func permits(_ url: URL?, bytes: Int, mime: String?) -> Bool {
    url == sourceURL && sourceURL.scheme == "https" && sourceURL.host == "ml-assets.apple.com"
      && url?.query == nil && url?.user == nil && url?.password == nil && bytes == byteCount
      && ["application/zip", "application/octet-stream", "application/x-zip-compressed"].contains(
        mime ?? "")
  }
  static func read(_ url: URL) throws -> [Self] {
    let entries = try JSONDecoder().decode([Self].self, from: Data(contentsOf: url))
    for e in entries {
      guard e.adapterVersion == 1, e.byteCount > 0, e.byteCount <= 64 << 20,
        e.id.allSatisfy({ $0.isLetter || $0.isNumber }), e.sha256.count == 64,
        e.parts.count <= 3,
        e.parts.allSatisfy({ p in
          [
            "Manifest.json", "Data/com.apple.CoreML/model.mlmodel",
            "Data/com.apple.CoreML/weights/weight.bin",
          ].contains(p.name) && p.method == 8 && p.expanded > 0 && p.expanded <= 64 << 20
            && p.offset >= 0 && p.length > 0 && p.offset <= e.byteCount - p.length
        })
      else { throw Failure(error: "model") }
    }
    return entries
  }
  static var catalog: [Self] {
    guard let url = Bundle.main.url(forResource: "Models", withExtension: "json") else { return [] }
    return (try? read(url)) ?? []
  }
}

struct Installation: Codable, Sendable {
  let key, folder, system: String
  let tested: Date
  let local: Bool
  let bytes: Int
}

struct ModelStorage: Sendable {
  let root: URL
  static var shared: Self {
    Self(
      root: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Madar/Models", isDirectory: true))
  }
  func file(_ name: String) -> URL { root.appendingPathComponent(name) }
  func setup() throws {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    var folder = root
    try folder.setResourceValues(values)
  }
  func index(_ model: CatalogModel) -> URL { file(model.id + ".json") }
  func versions(_ model: CatalogModel) -> [Installation] {
    guard let data = try? Data(contentsOf: index(model)),
      let all = try? JSONDecoder().decode([Installation].self, from: data)
    else { return [] }
    return all.filter { item in
      UUID(uuidString: item.folder) != nil && item.key.hasPrefix(model.id + "-")
        && FileManager.default.fileExists(atPath: file(item.folder + "/Model.mlmodelc").path)
    }
  }
  func activate(_ items: [Installation], model: CatalogModel) throws {
    let old = versions(model)
    let next = Array(items.prefix(2))
    for record in next {
      guard record.key.hasPrefix(model.id + "-"), UUID(uuidString: record.folder) != nil,
        FileManager.default.fileExists(atPath: file(record.folder + "/Model.mlmodelc").path)
      else { throw Failure(error: "model") }
    }
    try JSONEncoder().encode(next).write(to: index(model), options: .atomic)
    for item in old where !next.contains(where: { $0.folder == item.folder }) {
      try? FileManager.default.removeItem(at: file(item.folder))
    }
  }
  func clean(_ models: [CatalogModel]) {
    let keep = Set(models.flatMap(versions).map(\.folder))
    for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [] {
      if (UUID(uuidString: name) != nil && !keep.contains(name)
        && FileManager.default.fileExists(atPath: file(name + "/.staging").path))
        || name.hasSuffix(".transfer") || name.hasPrefix(".stage-")
      {
        try? FileManager.default.removeItem(at: file(name))
      }
    }
  }
  func hasSpace(_ model: CatalogModel) -> Bool {
    let attrs = try? FileManager.default.attributesOfFileSystem(forPath: root.path)
    return (attrs?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0 >= Int64(model.budget)
  }
}

#if canImport(CryptoKit) || MADAR_LINUX_CHECK
  enum PinnedModel {
    static func check(_ file: URL, size: Int, sha: String) throws {
      let a = try file.resourceValues(forKeys: [
        .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
      ])
      guard a.isRegularFile == true, a.isSymbolicLink != true, a.fileSize == size else {
        throw Failure(error: "model")
      }
      let stream = try FileHandle(forReadingFrom: file)
      defer { try? stream.close() }
      #if MADAR_LINUX_CHECK
        var h = SHA256_CTX()
        SHA256_Init(&h)
      #else
        var h = SHA256()
      #endif
      while let block = try stream.read(upToCount: 1 << 20), !block.isEmpty {
        try Task.checkCancellation()
        #if MADAR_LINUX_CHECK
          _ = block.withUnsafeBytes { SHA256_Update(&h, $0.baseAddress, $0.count) }
        #else
          h.update(data: block)
        #endif
      }
      #if MADAR_LINUX_CHECK
        var result = [UInt8](repeating: 0, count: 32)
        SHA256_Final(&result, &h)
      #else
        let result = h.finalize()
      #endif
      guard result.map({ String(format: "%02x", $0) }).joined() == sha else {
        throw Failure(error: "hash")
      }
    }
    // The signed app's catalog determines every path and byte range. No archive-controlled name is used.
    static func stage(_ input: URL, to source: URL, model: CatalogModel) throws {
      let fm = FileManager.default
      let package = input.pathExtension.lowercased() == "mlpackage"
      guard !package || !model.parts.isEmpty else { throw Failure(error: "model") }
      if !package {
        try check(input, size: model.byteCount, sha: model.sha256)
        if model.parts.isEmpty {
          try fm.copyItem(at: input, to: source)
          try check(source, size: model.byteCount, sha: model.sha256)
          return
        }
      }
      for part in model.parts {
        try Task.checkCancellation()
        let file = source.appendingPathComponent(part.name)
        try fm.createDirectory(
          at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if package {
          var original = input
          for component in [String("")] + part.name.split(separator: "/").map(String.init) {
            if !component.isEmpty { original.appendPathComponent(component) }
            guard try original.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true
            else { throw Failure(error: "model") }
          }
          try check(original, size: part.expanded, sha: part.sha256)
          try fm.copyItem(at: original, to: file)
        } else {
          let handle = try FileHandle(forReadingFrom: input)
          defer { try? handle.close() }
          try handle.seek(toOffset: UInt64(part.offset))
          guard let data = try handle.read(upToCount: part.length), data.count == part.length
          else { throw Failure(error: "model") }
          var result = Data(count: part.expanded)
          let length = result.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
            data.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
              #if MADAR_LINUX_CHECK
                madar_inflate(out.baseAddress, part.expanded, src.baseAddress, part.length)
              #else
                compression_decode_buffer(
                  out.bindMemory(to: UInt8.self).baseAddress!, part.expanded,
                  src.bindMemory(to: UInt8.self).baseAddress!, part.length, nil, COMPRESSION_ZLIB)
              #endif
            }
          }
          guard length == part.expanded else { throw Failure(error: "model") }
          try result.write(to: file, options: .withoutOverwriting)
        }
        try check(file, size: part.expanded, sha: part.sha256)
      }
    }
  }
#endif
