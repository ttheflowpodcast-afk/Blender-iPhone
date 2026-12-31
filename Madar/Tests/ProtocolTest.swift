import Foundation

@main struct Check {
  static func main() throws {
    for text in [
      "زيد ضو دافي من اللور وخلي الكاميرا تقرّب بشوية فـ ٣ ثواني",
      "Add a warm light and move camera closer in 3 seconds", "أضف ضوءًا دافئًا خلف المجسم",
    ] {
      let steps = try MadarToolRegistry.plan(text)
      print("PLAN", steps)
      if text.contains("3") || text.contains("٣") {
        precondition(steps.count == 2 && steps.last?.amount == 3)
      }
    }
    for text in [
      "", "لا تضف ضوء دافئ", "ما تزيدش ضو دافي", "do not move camera closer",
      "move camera closer 100", "warm light or roughness", "camera closer 2 4",
    ] {
      precondition((try? MadarToolRegistry.plan(text)) == nil)
    }
    precondition(
      MadarToolRegistry.wantsTile(
        "صايب ليا زليج مغربي أزرق وأبيض لهاد الحيط، وورّيني النتيجة قبل ما تطبّقها"))
    precondition(!MadarToolRegistry.wantsTile("لا تصنع زليج"))
    precondition(!MadarToolRegistry.wantsTile("ما تصايبش زليج قبل ما نطلب"))
    let host = "127.0.0.1:9555"
    func request(_ extras: String, body: String = "{}") -> Data {
      Data(
        "POST /mcp HTTP/1.1\r\nHost: \(host)\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\n\(extras)\r\n\(body)"
          .utf8)
    }
    let data = request("")
    for i in 0..<data.count {
      let incomplete = try PhoneRequest.parse(Data(data.prefix(i)), host: host)
      precondition(incomplete == nil)
    }
    let valid = try PhoneRequest.parse(data, host: host)
    precondition(valid?.path == "/mcp")
    for d in [
      request("Origin: https://example.org\r\n"), request("Host: localhost\r\n"),
      request("Transfer-Encoding: chunked\r\n"), data + data, Data(count: 270337),
    ] {
      do {
        _ = try PhoneRequest.parse(d, host: host)
        fatalError("accepted")
      } catch {}
    }
    print("SWIFT_HTTP_POLICY_PASS")
  }
}
