import Foundation
import FoundationNetworking

enum ServiceFixture {
  static func loopback(_ req: URLRequest) throws -> URLRequest {
    guard let url = req.url, let host = url.host, host == "127.0.0.1", url.port != nil,
      var c = URLComponents(url: url, resolvingAgainstBaseURL: false)
    else { throw Failure(error: "permission") }
    c.scheme = "http"
    var fixture = req
    fixture.url = c.url
    return fixture
  }
}
@main struct Test {
  static func main() async {
    do {
      let host = CommandLine.arguments[1]
      func moved(_ target: String) throws -> URLRequest {
        try IsolatedSession.assetRequest(
          HTTPURLResponse(
            url: URL(string: "https://cloud.comfy.org/api/v2/assets/test/content")!,
            statusCode: 302, httpVersion: "HTTP/1.1", headerFields: ["Location": target])!)
      }
      let signed = try moved("https://cdn.example.com/artifact?expires=1")
      precondition(signed.allHTTPHeaderFields?.isEmpty != false)
      for bad in [
        "http://cdn.example.com", "https://127.0.0.1/path", "https://user@cdn.example.com/path",
        "https://server.local/path",
      ] {
        precondition((try? moved(bad)) == nil)
      }
      for input in [
        "http://host", "https://user@host", "https://host?token=bad", "https://host/#target",
      ] {
        precondition((try? IsolatedSession(address: input, secret: "private")) == nil)
      }
      precondition((try? ComfyService(site: .local, address: host, token: "test")) == nil)
      let client = try RemoteCatalog(address: host + "/mcp", token: "fixture")
      let detail = try await client.describe()
      precondition(detail["tools"] == ["materials_list"])
      let items = try await client.swatches()
      precondition(items.map { $0.id } == ["Blue", "Sand"] && items[0].rough == 0.42)
      print("EXTERNAL_SWATCH_FILTER_PASS")
      let redirected = try RemoteCatalog(address: host + "/redirect", token: "fixture")
      do {
        _ = try await redirected.describe()
        fatalError()
      } catch {}
      let site = try ComfyService(site: .privateServer, address: host, token: "fixture")
      let catalog = try Workflow.all(
        Data(contentsOf: URL(fileURLWithPath: "Madar/Resources/Workflows.json")))
      let missing = try await site.probe(catalog[0])
      precondition(missing == ["SaveImage"])
      let record = StudioJob(
        id: UUID().uuidString, host: host, site: .privateServer, template: "pass", started: Date(),
        seed: nil, status: "queued")
      do {
        try await site.cancel(record)
        fatalError()
      } catch {}
      let pending = try await site.poll(record)
      precondition(pending == nil)
      do {
        _ = try await site.poll(record)
        fatalError()
      } catch {}
      let content = try await site.poll(record)
      precondition(content == Data("asset".utf8))
      print("SIMULATED_NO_INTERRUPT_REDIRECT_REJECT_RESUME_DOWNLOAD_PASS")
    } catch {
      print("Service error", error)
      exit(1)
    }
  }
}
