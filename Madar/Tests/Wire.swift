import Foundation

// Executed inside the host Blender process. The app uses the same Scene.swift and native queue.
@_cdecl("madar_test_request")
public func submit() -> UInt64 {
  do {
    return try MadarBridge.send(Request(op: "inspect", rev: 0, values: [:]))
  } catch { return 0 }
}
@_cdecl("madar_test_poll")
public func poll(_ token: UInt64) -> Int32 {
  do {
    guard let s = try MadarBridge.read(token) else { return 0 }
    return s.frame == 1 && s.objects.contains(where: { $0.name == "Cube" }) ? 1 : -1
  } catch {
    print(error)
    return -1
  }
}

// Drive the production request encoder and snapshot decoder for each test command.
@_cdecl("madar_command")
public func command(_ input: UnsafePointer<CChar>) -> UInt64 {
  do {
    let data = Data(bytes: input, count: strlen(input))
    guard var args = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let op = args.removeValue(forKey: "op") as? String,
      let rev = args.removeValue(forKey: "rev") as? Int
    else { return 0 }
    if let line = args.removeValue(forKey: "chatFixture") as? String {
      var parser = ChatStream()
      guard let answer = try parser.consume(line, editing: true) else { return 0 }
      args["actions"] = answer.actions
    }
    return try MadarBridge.send(Request(op: op, rev: rev, values: args))
  } catch {
    print(error)
    return 0
  }
}

@_cdecl("madar_reply")
public func reply(_ token: UInt64, _ output: UnsafeMutableRawPointer, _ capacity: Int32) -> Int32 {
  let data: Data
  do {
    guard let scene = try MadarBridge.read(token) else { return 0 }
    data = try JSONEncoder().encode(scene)
  } catch let problem as Failure {
    guard let encoded = try? JSONSerialization.data(withJSONObject: ["error": problem.error]) else {
      return -1
    }
    data = encoded
  } catch {
    print(error)
    return -1
  }
  guard data.count < Int(capacity) else { return -1 }
  data.copyBytes(to: output.assumingMemoryBound(to: UInt8.self), count: data.count)
  output.storeBytes(of: UInt8(0), toByteOffset: data.count, as: UInt8.self)
  return Int32(data.count)
}
