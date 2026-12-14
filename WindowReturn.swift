import AppKit

// Keep the exact AX element from the menu. Never look up a window by title or index again.
@MainActor struct WindowReturn {
  let source: CGRect
  let destination: CGRect
  let frame: () -> CGRect?
  let isFull: () -> Bool
  let setFull: (Bool) -> Bool
  let move: () -> Bool
  let raise: () -> Void
  var pause: () async -> Void = { try? await Task.sleep(nanoseconds: 100_000_000) }

  nonisolated static func contains(_ display: CGRect, _ rect: CGRect?) -> Bool {
    guard let rect else { return false }
    return display.contains(CGPoint(x: rect.midX, y: rect.midY))
  }

  // AXFullScreen can flip before the Space animation finishes. Wait for stable geometry.
  private func settled(full: Bool, on display: CGRect? = nil) async -> Bool {
    var previous: CGRect?
    var stable = 0
    for tick in 1...120 {
      await pause()
      guard let rect = frame(), isFull() == full,
        display.map({ Self.contains($0, rect) }) ?? true
      else { stable = 0; continue }
      stable = previous == rect ? stable + 1 : 0
      previous = rect
      if stable >= 2 && tick >= (display == nil || full ? 10 : 3) { return true }
    }
    return false
  }

  func run() async -> String? {
    guard Self.contains(source, frame()) else { return "That window moved or closed. Choose it again." }
    let restore = isFull()
    if restore {
      guard setFull(false), await settled(full: false) else {
        return "Couldn’t exit full screen. Exit manually and try again."
      }
    }
    // Some apps restore their previous windowed position on the main display.
    if !Self.contains(destination, frame()) {
      guard move(), await settled(full: false, on: destination) else {
        if restore && Self.contains(source, frame()) { _ = setFull(true) }
        return "Couldn’t bring that window back. Check its position and try again."
      }
    }
    raise()
    if restore {
      await pause()
      guard Self.contains(destination, frame()), setFull(true),
        await settled(full: true, on: destination)
      else { return "Couldn’t verify full screen on the main display. Check the window and toggle full screen manually." }
    }
    return nil
  }
}

extension WindowMover {
  static func attribute<T>(_ window: AXUIElement, _ name: String) -> T? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(window, name as CFString, &value)
    return value as? T
  }

  struct Choice {
    let app: NSRunningApplication
    let window: AXUIElement
    let label: String
    let display: NSScreen

    @MainActor func operation() -> WindowReturn {
      let main = NSScreen.primary
      let bounds = main.bounds
      let origin = display.bounds
      return WindowReturn(source: origin, destination: bounds, frame: {
        guard !app.isTerminated, CGMainDisplayID() == main.number,
          NSScreen.find(display.number)?.bounds == origin, main.bounds == bounds,
          attribute(window, kAXMinimizedAttribute) != true else { return nil }
        return WindowMover.frame(window)
      }, isFull: { attribute(window, "AXFullScreen") ?? false },
      setFull: { full in
        AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, full as CFBoolean) == .success
      }, move: { WindowMover.move(window, to: main) }, raise: {
        app.activate(options: [])
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
      })
    }
  }

  static func choices() -> [Choice] {
    let screens = NSScreen.screens.filter { $0.number != CGMainDisplayID() }
    var choices = [Choice]()
    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular
      && app.processIdentifier != getpid() {
      for (index, window) in windows(app).enumerated() {
        AXUIElementSetMessagingTimeout(window, 0.35)
        guard let rect = frame(window),
          let display = screens.first(where: { WindowReturn.contains($0.bounds, rect) }),
          attribute(window, kAXMinimizedAttribute) != true else { continue }
        let name = app.localizedName ?? "App"
        let title: String = attribute(window, kAXTitleAttribute) ?? ""
        let short = title.split(whereSeparator: { $0.isNewline }).joined(separator: " ")
        let text = short.count > 64 ? String(short.prefix(44)) + "…" + short.suffix(16) : short
        let label = name + " · " + String(index + 1) + (text.isEmpty ? "" : " — " + text)
        choices.append(Choice(app: app, window: window, label: label, display: display))
      }
    }
    return choices.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
  }
}
