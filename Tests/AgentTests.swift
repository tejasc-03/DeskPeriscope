import AppKit

@main struct AgentTests {
  static func main() {
    func parse(_ text: String) -> Result<AgentRequest, AgentError> {
      Result { try AgentRequest.parse(text.split(separator: " ").map(String.init)) }
        .mapError { $0 as! AgentError }
    }
    func ok(_ text: String, _ expected: AgentRequest) {
      precondition(parse(text) == .success(expected), text)
    }
    func bad(_ text: String) {
      if case .success = parse(text) { preconditionFailure(text) }
    }
    ok("display list", .list)
    ok("display add", .add(width: 1280, height: 720, apps: [], keep: false, minutes: nil))
    ok(
      "display add --width 1800 --height 1200 --app com.example.One --app Two --minutes 180",
      .add(
        width: 1800, height: 1200, apps: ["com.example.One", "Two"], keep: false, minutes: 180))
    ok("display add --keep", .add(width: 1280, height: 720, apps: [], keep: true, minutes: nil))
    ok("display remove 2", .remove(slot: 2))
    ok("window move --app com.example.One --display 2", .move(app: "com.example.One", display: "2"))
    ok("window move --display id:64 --app Notes", .move(app: "Notes", display: "id:64"))
    // Sizes outside what a virtual display can reasonably be are refused, not clamped.
    bad("display add --width 320")
    bad("display add --width 2561")
    bad("display add --height 1601")
    bad("display add --width wide")
    bad("display add --width 1800 --width 1900")
    bad("display add --keep --minutes 5")
    bad("display add --minutes 0")
    bad("display add --width")
    bad("display add --width --height 900")
    bad("display add extra")
    bad("display add --display 2")
    bad("display remove")
    bad("display remove 0")
    bad("display remove 4")
    bad("display list --keep")
    bad("window move --app Notes")
    bad("window move --display 1")
    bad("window resize --app Notes --display 1")
    bad("display")
    bad("")
    // Only requests reach the client. Everything else starts the app as usual.
    precondition(AgentClient.run(["DeskPeriscope"]) == nil)
    precondition(AgentClient.run(["DeskPeriscope", "--monitor-test"]) == nil)
    precondition(AgentClient.run(["DeskPeriscope", "display", "add", "--width", "9"]) == 2)
    let json = AgentRequest.json(["error": "x"])
    precondition(json.contains("\"error\""))
    print("Agent request checks passed")
  }
}
