import AppKit

// Observe window births, not focus changes. Keep identities across Space changes
// and minimization, then forget them when WindowServer drops the window.
struct PlacementHistory {
  struct ID: Hashable {
    let pid: pid_t
    let number: CGWindowID
  }
  private var observed = [ID: TimeInterval]()
  private var layout = [CGDirectDisplayID: CGRect]()

  mutating func begin(_ screens: [CGDirectDisplayID: CGRect]) {
    if screens != layout {
      layout = screens
      observed = observed.filter { $0.value == -.infinity }
    }
  }

  mutating func shouldReturn(_ id: ID, virtual: Bool, now: TimeInterval,
                             explicit: Bool) -> Bool {
    let deadline = observed[id] ?? (now + 2)
    observed[id] = explicit ? -.infinity : deadline
    return virtual && !explicit && now <= deadline
  }

  mutating func finish(_ live: Set<ID>) {
    observed = observed.filter { live.contains($0.key) }
  }

  mutating func keep(_ id: ID) { observed[id] = -.infinity }
}

final class Placement {
  private var history = PlacementHistory()
  private var sent = [(AXUIElement, TimeInterval)]()
  private var timer: Timer?
  var owns: (CGDirectDisplayID) -> Bool = { _ in false }
  private let defaults = UserDefaults.standard

  func update() {
    timer?.invalidate()
    timer = nil
    history = PlacementHistory()
    guard defaults.bool(forKey: "physicalWindows") else { return }
    timer = .scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] _ in
      self?.scan()
    }
  }

  func allow(_ window: AXUIElement) {
    guard timer != nil else { return }
    sent.append((window, ProcessInfo.processInfo.systemUptime + 4))
  }

  func scan() {
    guard WindowMover.allowed, let main = NSScreen.screens.first, !owns(main.number) else { return }
    let screens = NSScreen.screens
    let virtual = screens.filter { owns($0.number) && $0.number != CGMainDisplayID() }
    guard !virtual.isEmpty,
      let rows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], 0)
        as? [[String: Any]] else { return }
    let now = ProcessInfo.processInfo.systemUptime
    sent.removeAll { $0.1 < now }
    history.begin(Dictionary(uniqueKeysWithValues: screens.map { ($0.number, $0.bounds) }))
    var live = Set<PlacementHistory.ID>()
    for row in rows {
      guard row[kCGWindowLayer as String] as? Int == 0,
        let pid = row[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
        let number = row[kCGWindowNumber as String] as? CGWindowID else { continue }
      let id = PlacementHistory.ID(pid: pid, number: number)
      live.insert(id)
      guard row[kCGWindowIsOnscreen as String] as? Bool == true,
        let bounds = row[kCGWindowBounds as String] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: bounds), frame.width > 45, frame.height > 35
      else { continue }
      let onPeek = virtual.contains { WindowReturn.contains($0.bounds, frame) }
      let dragging = onPeek && NSEvent.pressedMouseButtons & 1 != 0
        && CGEvent(source: nil).map({ frame.contains($0.location) }) == true
      guard history.shouldReturn(id, virtual: onPeek, now: now, explicit: dragging),
        let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
        app.bundleIdentifier != WindowMover.phone else { continue }
      // Only a launcher explicitly targeting this bundle may opt out for one launch.
      if let permit = defaults.dictionary(forKey: "peekLaunch"),
        permit["bundle"] as? String == app.bundleIdentifier,
        let expiry = permit["until"] as? Double, expiry > Date().timeIntervalSince1970 {
        history.keep(id)
        defaults.removeObject(forKey: "peekLaunch")
        continue
      }
      let matches = WindowMover.windows(app).filter { window in
        guard let actual = WindowMover.frame(window) else { return false }
        return abs(actual.minX - frame.minX) < 2 && abs(actual.minY - frame.minY) < 2
          && abs(actual.width - frame.width) < 2 && abs(actual.height - frame.height) < 2
      }
      guard matches.count == 1, let window = matches.first else { continue }
      if sent.contains(where: { CFEqual($0.0, window) }) {
        history.keep(id)
        continue
      }
      guard WindowMover.attribute(window, "AXFullScreen") != true,
        WindowMover.attribute(window, kAXMinimizedAttribute) != true,
        WindowMover.attribute(window, kAXSubroleAttribute) == kAXStandardWindowSubrole else { continue }
      _ = WindowMover.move(window, to: main)
    }
    history.finish(live)
  }
}
