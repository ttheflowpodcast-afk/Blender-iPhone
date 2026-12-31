import Foundation

enum ChatIssue: String, Error {
  case cancelled = "Sign-in cancelled."
  case access = "Approve ChatGPT plan access with an eligible account."
  case identity = "Could not verify the ChatGPT account."
  case network = "Connection interrupted. Check your network and try again."
  case limit = "Usage limit reached. Check your ChatGPT plan."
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
  static func event(_ line: String) throws -> (String, Bool)? {
    guard line.hasPrefix("data:") else { return nil }
    let data = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
    guard data != "[DONE]",
      let row = try? JSONSerialization.jsonObject(with: Data(data.utf8)) as? [String: Any],
      let kind = row["type"] as? String
    else { throw ChatIssue.incomplete }
    switch kind {
    case "response.completed": return ("", true)
    case "response.output_text.delta", "response.refusal.delta":
      return (row["delta"] as? String ?? "", false)
    case "response.failed", "error", "response.incomplete":
      throw data.contains("usage_limit") || data.contains("rate_limit")
        ? ChatIssue.limit : ChatIssue.incomplete
    default: return nil
    }
  }
  static func proposal(_ text: String) -> [MadarToolRegistry.Step]? {
    guard let line = text.split(separator: "\n").last, line.hasPrefix("MADAR "),
      line.utf8.count < 500,
      let list = try? JSONDecoder().decode(
        [MadarToolRegistry.Step].self,
        from: Data(line.dropFirst(6).utf8)), (1...3).contains(list.count),
      Set(list.map { $0.action.rawValue }).count == list.count,
      list.allSatisfy({
        $0.valid && $0.amount.rounded() == $0.amount && $0.amount >= 0
          && ($0.action != .dolly || $0.amount >= 1)
      })
    else { return nil }
    return list
  }
}
