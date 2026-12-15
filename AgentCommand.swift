import AppKit

// Scripts and agents ask the running app for displays through the app's own executable,
// for example `DeskPeriscope display add --width 1800 --height 1200`. The request travels
// as a distributed notification, so there is no socket, helper tool or second copy of the
// display code, and a display made this way gets the same window rules as any other.
struct AgentError: Error, Equatable {
  let message: String
}

enum AgentRequest: Equatable {
  case list
  case add(width: Int, height: Int, apps: [String], keep: Bool, minutes: Int?)
  case remove(slot: Int)
  case move(app: String, display: String)

  static let bundle = "io.github.tejasc-03.DeskPeriscope"
  static let request = Notification.Name(bundle + ".agent.request")
  static let reply = Notification.Name(bundle + ".agent.reply")
  static let slots = 1...3
  static let widths = 640...2560
  static let heights = 400...1600
  static let defaultSize = (width: 1280, height: 720)
  static let usage = """
    Ask the running DeskPeriscope for a virtual display. Answers are JSON on standard output.

      DeskPeriscope display list
      DeskPeriscope display add [--width 640-2560] [--height 400-1600] [--app ID]...
                                [--minutes 1-1440 | --keep]
      DeskPeriscope display remove SLOT
      DeskPeriscope window move --app ID --display SLOT|main|id:NUMBER

    display add     Creates the next free Peek desktop (1280 × 720 points unless sized) and
                    prints its slot, display id and position. It goes away when DeskPeriscope
                    quits or after --minutes. --keep restores it on every launch instead.
    --app ID        A bundle identifier or app name whose windows belong on that display.
                    "Keep new windows off Peek" leaves those windows there.
    window move     Moves an app's windows to a display with DeskPeriscope's Accessibility
                    access, shrinks any that are too large for it and marks the app as
                    belonging there. Moving to main clears that mark.

    Positions are global points with the origin at the top left of the main display.
    """

  static func parse(_ arguments: [String]) throws -> AgentRequest {
    var rest = arguments[...]
    guard let noun = rest.popFirst(), let verb = rest.popFirst() else {
      throw AgentError(message: "Expected a command such as 'display list'.")
    }
    var options = [String: [String]]()
    var flags = Set<String>()
    var plain = [String]()
    while let word = rest.popFirst() {
      if word == "--keep" {
        flags.insert(word)
      } else if word.hasPrefix("--") {
        guard let value = rest.popFirst(), !value.hasPrefix("--") else {
          throw AgentError(message: "\(word) needs a value.")
        }
        options[word, default: []].append(value)
      } else {
        plain.append(word)
      }
    }
    func only(_ allowed: Set<String>, plain count: Int) throws {
      if let extra = options.keys.sorted().first(where: { !allowed.contains($0) })
        ?? flags.sorted().first(where: { !allowed.contains($0) })
      {
        throw AgentError(message: "\(noun) \(verb) does not take \(extra).")
      }
      guard plain.count == count else {
        throw AgentError(message: "\(noun) \(verb) takes \(count) plain argument(s).")
      }
    }
    func single(_ name: String) throws -> String? {
      guard let values = options[name] else { return nil }
      guard values.count == 1 else { throw AgentError(message: "Give \(name) once.") }
      return values[0]
    }
    func number(_ name: String, _ range: ClosedRange<Int>) throws -> Int? {
      guard let text = try single(name) else { return nil }
      guard let value = Int(text), range.contains(value) else {
        throw AgentError(
          message: "\(name) must be a whole number from \(range.lowerBound) to \(range.upperBound).")
      }
      return value
    }
    func names(_ values: [String]) throws -> [String] {
      for value in values where value.isEmpty || value.count > 200 {
        throw AgentError(message: "--app needs a bundle identifier or an app name.")
      }
      return values
    }
    switch (noun, verb) {
    case ("display", "list"):
      try only([], plain: 0)
      return .list
    case ("display", "add"):
      try only(["--width", "--height", "--app", "--minutes", "--keep"], plain: 0)
      let minutes = try number("--minutes", 1...1440)
      let keep = flags.contains("--keep")
      if keep && minutes != nil {
        throw AgentError(message: "Use --keep or --minutes, not both.")
      }
      return .add(
        width: try number("--width", widths) ?? defaultSize.width,
        height: try number("--height", heights) ?? defaultSize.height,
        apps: try names(options["--app"] ?? []), keep: keep, minutes: minutes)
    case ("display", "remove"):
      try only([], plain: 1)
      guard let slot = Int(plain[0]), slots.contains(slot) else {
        throw AgentError(
          message: "Give the slot to remove, from \(slots.lowerBound) to \(slots.upperBound).")
      }
      return .remove(slot: slot)
    case ("window", "move"):
      try only(["--app", "--display"], plain: 0)
      guard let app = try single("--app"), let display = try single("--display") else {
        throw AgentError(message: "window move needs --app and --display.")
      }
      return .move(app: try names([app])[0], display: display)
    default:
      throw AgentError(message: "Unknown command '\(noun) \(verb)'.")
    }
  }

  static func json(_ value: [String: Any]) -> String {
    let data = try? JSONSerialization.data(
      withJSONObject: value, options: [.prettyPrinted, .sortedKeys])
    return data.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
  }
}

enum AgentClient {
  // An exit code when the arguments are a request, nil to start the app as usual.
  static func run(_ arguments: [String]) -> Int32? {
    let args = Array(arguments.dropFirst())
    guard let noun = args.first, noun == "display" || noun == "window" else { return nil }
    func complain(_ text: String) {
      FileHandle.standardError.write(Data((text + "\n").utf8))
    }
    if args.count == 1 || args[1] == "help" || args.contains("--help") {
      print(AgentRequest.usage)
      return 0
    }
    do {
      _ = try AgentRequest.parse(args)
    } catch {
      complain((error as? AgentError)?.message ?? "Invalid request.")
      complain("Run 'DeskPeriscope display help' for the commands.")
      return 2
    }
    let id = UUID().uuidString
    var answer: [AnyHashable: Any]?
    let center = DistributedNotificationCenter.default()
    let token = center.addObserver(forName: AgentRequest.reply, object: id, queue: .main) {
      answer = $0.userInfo
    }
    defer { center.removeObserver(token) }
    let running = NSRunningApplication.runningApplications(
      withBundleIdentifier: AgentRequest.bundle)
    if running.isEmpty && Bundle.main.bundleURL.pathExtension == "app" {
      let config = NSWorkspace.OpenConfiguration()
      config.activates = false
      config.addsToRecentItems = false
      NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config)
    }
    // Repeat the request until the app answers. The identifier lets it ignore repeats.
    let deadline = Date().addingTimeInterval(25)
    var next = Date.distantPast
    while answer == nil && Date() < deadline {
      if Date() >= next {
        center.postNotificationName(
          AgentRequest.request, object: id, userInfo: ["args": args], deliverImmediately: true)
        next = Date().addingTimeInterval(1)
      }
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    guard let answer, let text = answer["json"] as? String else {
      complain("DeskPeriscope did not answer. Open the app, finish setup and try again.")
      return 1
    }
    print(text)
    return answer["ok"] as? Bool == true ? 0 : 1
  }
}
