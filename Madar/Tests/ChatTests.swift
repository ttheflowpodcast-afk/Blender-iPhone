import Foundation

@main struct ChatTests {
  static func main() throws {
    let state = "trial"
    let path = "/auth/callback?state=trial&code=key&client_id=registered"
    let pair = try ChatContract.callback(path, state: state, client: nil)
    precondition(pair.0 == "registered" && pair.1 == "key")
    for bad in [
      path + "&state=trial", path + "&error=access_denied", "/auth/callback?state=trial&code=key",
      path.replacingOccurrences(of: "trial", with: "unexpected"),
      path.replacingOccurrences(of: "registered", with: ChatContract.dynamic),
    ] {
      precondition((try? ChatContract.callback(bad, state: state, client: nil)) == nil)
    }
    precondition((try? ChatContract.callback(path, state: state, client: "other")) == nil)
    let claims: [String: Any] = [
      "sub": "owner", "iss": ChatContract.issuer, "exp": 20.0, "iat": 1.0, "nonce": "n",
      "aud": "id",
    ]
    let subject = try ChatContract.validate(claims, client: "id", nonce: "n", now: 10)
    precondition(subject == "owner")
    for field in ["sub", "iss", "exp", "nonce", "aud", "iat"] {
      var invalid = claims
      invalid.removeValue(forKey: field)
      precondition((try? ChatContract.validate(invalid, client: "id", nonce: "n", now: 10)) == nil)
    }
    precondition((try? ChatContract.validate(claims, client: "id", nonce: "n", now: 21)) == nil)
    var stream = ChatStream()
    let delta = try stream.consume(
      #"data: {"type":"response.output_text.delta","delta":"مرحبا"}"#, editing: false)
    precondition(delta == nil && stream.text == "مرحبا")
    let done =
      #"data: {"type":"response.completed","response":{"status":"completed","usage":{"total_tokens":74}}}"#
    let text = try stream.consume(done, editing: false)
    precondition(text?.text == "مرحبا" && text?.usage == 74 && text?.actions.isEmpty == true)
    let call =
      #"data: {"type":"response.output_item.done","item":{"type":"function_call","namespace":"madar","name":"edit_scene","arguments":"{\"summary\":\"كرة\",\"actions\":[{\"action\":\"object_create\",\"kind\":\"sphere\"}]}"}}"#
    var editor = ChatStream()
    let pending = try editor.consume(call, editing: true)
    precondition(pending == nil)
    let answer = try editor.consume(done, editing: true)
    precondition(answer?.text == "كرة" && answer?.actions.first?["kind"] as? String == "sphere")
    precondition((try? editor.consume(done, editing: false)) == nil)
    for line in [
      call, #"data: {"type":"response.failed"}"#, #"data: {"type":"response.incomplete"}"#,
      "data: [DONE]",
    ] {
      do {
        _ = try editor.consume(line, editing: true)
        fatalError("accepted incomplete or repeated call")
      } catch is ChatIssue {}
    }
    var fallback = ChatStream()
    _ = try fallback.consume(
      #"data: {"type":"response.output_text.delta","delta":"{\"summary\":\"حذف\",\"actions\":[{\"action\":\"delete\"}]}"}"#,
      editing: true, fallback: true)
    let deletion = try fallback.consume(done, editing: true, fallback: true)
    precondition(deletion?.actions.count == 1)
    for (code, issue) in [
      ("subscription_sharing_usage_limit_exceeded", ChatIssue.limit),
      ("rate_limit_exceeded", .rate), ("subscription_sharing_usage_unavailable", .unavailable),
      ("subscription_sharing_unsupported_capability", .capability),
    ] {
      let row = ["error": ["code": code]]
      precondition(ChatContract.problem(row) == issue)
      let line = #"data: {"type":"response.failed","response":{"error":{"code":"\#(code)"}}}"#
      do {
        _ = try editor.consume(line, editing: true)
        fatalError("expected error")
      } catch let error as ChatIssue { precondition(error == issue) }
    }
    precondition(ChatContract.problem([:], status: 429) == .rate)
    print("CHAT_CONTRACT_PASS")
  }
}
