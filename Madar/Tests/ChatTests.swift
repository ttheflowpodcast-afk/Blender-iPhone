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
    let part = try ChatContract.event(
      #"data: {"type":"response.output_text.delta","delta":"مرحبا"}"#)
    let done = try ChatContract.event(#"data: {"type":"response.completed"}"#)
    precondition(part?.0 == "مرحبا" && done?.1 == true)
    precondition((try? ChatContract.event(#"data: {"type":"response.failed"}"#)) == nil)
    precondition(ChatContract.proposal(#"MADAR [{"action":"warm","amount":350}]"#)?.count == 1)
    for proposal in [
      #"MADAR [{"action":"delete","amount":1}]"#,
      #"MADAR [{"action":"warm","amount":0}]"#,
      #"MADAR [{"action":"dolly","amount":1},{"action":"dolly","amount":2}]"#,
    ] {
      precondition(ChatContract.proposal(proposal) == nil)
    }
    print("CHAT_CONTRACT_PASS")
  }
}
