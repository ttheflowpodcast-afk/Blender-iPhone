import Foundation

enum ChatIssue: String, Error {
  case cancelled = "Sign-in cancelled."
  case access = "Approve ChatGPT plan access with an eligible account."
  case identity = "Could not verify the ChatGPT account."
  case network = "Connection interrupted. Check your network and try again."
  case limit = "Usage limit reached. Check your ChatGPT plan."
  case unavailable = "ChatGPT could not check usage. Try again later."
  case rate = "Too many requests. Wait before retrying."
  case capability = "This request is unsupported. Try another model."
  case invalidEdit = "Invalid edit. Nothing was sent to Blender."
  case session = "Sign in again to renew this session."
  case incomplete = "Reply incomplete. No changes were applied."
  case storage = "Keychain unavailable. Credentials stay in memory only."
  case revoke = "Signed out locally. Check access in ChatGPT settings."
}

enum ChatContract {
  static let issuer = "https://auth.openai.com"
  static let resource = "https://api.openai.com/v1"
  static let dynamic = "dynamic_agent_client"
  static let scope = "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct"
  static func form(_ values: [String: String]) -> String {
    let allowed = CharacterSet(
      charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    return values.sorted { $0.key < $1.key }.map { key, value in
      key + "=" + (value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
    }.joined(separator: "&")
  }
  static func callback(_ path: String, state: String, client: String?) throws -> (String, String) {
    guard path.hasPrefix("/auth/callback?"), let parts = URLComponents(string: path),
      parts.fragment == nil, let items = parts.queryItems,
      Set(items.map(\.name)).count == items.count
    else { throw ChatIssue.identity }
    func field(_ key: String) -> String? { items.first { $0.name == key }?.value }
    guard field("state") == state, (field("iss") ?? issuer) == issuer else {
      throw ChatIssue.identity
    }
    if field("error") != nil { throw ChatIssue.access }
    guard let code = field("code"), !code.isEmpty,
      let id = field("client_id") ?? client, !id.isEmpty, id != dynamic,
      client == nil || client == id
    else { throw ChatIssue.identity }
    return (id, code)
  }
  static func validate(_ body: [String: Any], client: String, nonce: String, now: Double) throws
    -> String
  {
    let aud = body["aud"] as? [String] ?? [body["aud"] as? String ?? ""]
    guard body["iss"] as? String == issuer, aud.contains(client),
      aud.count == 1 || body["azp"] as? String == client,
      body["azp"] == nil || body["azp"] as? String == client,
      body["nonce"] as? String == nonce, let sub = body["sub"] as? String, !sub.isEmpty,
      let exp = body["exp"] as? Double, exp > now,
      let iat = body["iat"] as? Double, iat <= now + 15, iat < exp,
      (body["nbf"] as? Double ?? 0) <= now + 15
    else { throw ChatIssue.identity }
    return sub
  }
  static func problem(_ row: [String: Any], status: Int = 0) -> ChatIssue {
    let response = row["response"] as? [String: Any] ?? row
    let error = response["error"] as? [String: Any] ?? response
    switch error["code"] as? String {
    case "subscription_sharing_usage_limit_exceeded", "usage_limit_exceeded": return .limit
    case "subscription_sharing_usage_unavailable": return .unavailable
    case "subscription_sharing_unsupported_capability": return .capability
    case "rate_limit_exceeded": return .rate
    default:
      switch status {
      case 400, 422: return .capability
      case 401: return .session
      case 403: return .access
      case 429: return .rate
      case 503: return .unavailable
      case 0: return .incomplete
      default: return .network
      }
    }
  }
}

struct ChatAnswer {
  var text = ""
  var actions = [[String: Any]]()
  var usage: Int?
}

struct ChatStream {
  private(set) var text = ""
  private var calls = [[String: Any]]()
  private var refused = false

  mutating func consume(_ line: String, editing: Bool, fallback: Bool = false) throws -> ChatAnswer?
  {
    guard line.hasPrefix("data:") else { return nil }
    let data = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
    guard data.utf8.count <= 2_097_152,
      let row = try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any],
      let kind = row["type"] as? String
    else { throw ChatIssue.incomplete }
    switch kind {
    case "response.output_text.delta", "response.refusal.delta":
      if kind == "response.refusal.delta" { refused = true }
      text += row["delta"] as? String ?? ""
      guard text.utf8.count <= 96000 else { throw ChatIssue.incomplete }
    case "response.output_item.done":
      if let item = row["item"] as? [String: Any], item["type"] as? String == "function_call" {
        guard calls.isEmpty else { throw ChatIssue.invalidEdit }
        calls.append(item)
      }
    case "response.failed", "error", "response.incomplete":
      throw ChatContract.problem(row)
    case "response.completed":
      guard let response = row["response"] as? [String: Any],
        response["status"] as? String == "completed",
        response["error"] == nil || response["error"] is NSNull
      else { throw ChatIssue.incomplete }
      let usage = response["usage"] as? [String: Any]
      let tokens = usage?["total_tokens"] as? Int
      var reply = ChatAnswer(
        text: text, usage: tokens.flatMap { (0...100_000_000).contains($0) ? $0 : nil })
      let output = response["output"] as? [[String: Any]] ?? []
      let final = output.filter { $0["type"] as? String == "function_call" }
      if !final.isEmpty { calls = final }
      var raw = ""
      if !calls.isEmpty {
        guard editing, !refused, !fallback, calls.count == 1, let call = calls.first,
          call["name"] as? String == "edit_scene",
          (call["namespace"] as? String ?? "madar") == "madar",
          (call["status"] as? String ?? "completed") == "completed",
          let arguments = call["arguments"] as? String
        else { throw ChatIssue.invalidEdit }
        raw = arguments
      } else if editing && fallback && !refused {
        raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
      } else {
        guard !text.isEmpty else { throw ChatIssue.incomplete }
        return reply
      }
      guard raw.utf8.count < 32768,
        let content = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
        let summary = content["summary"] as? String, summary.count <= 1600,
        let actions = content["actions"] as? [[String: Any]], actions.count <= 12,
        !summary.isEmpty, actions.allSatisfy({ $0["action"] is String })
      else { throw ChatIssue.invalidEdit }
      reply.text = summary
      reply.actions = actions
      return reply
    default: break
    }
    return nil
  }
}
