import AppKit

// Observe window births, not focus changes. Keep identities across Space changes
// and minimization, then forget them when WindowServer drops the window.
struct PlacementHistory {
  struct ID: Hashable {
    let pid: pid_t
    let number: CGWindowID
  }
  // A window is fresh for a moment after it first appears. One that shows up on a
  // virtual display while fresh is owed a return, and stays owed while its app is too
  // busy starting to answer Accessibility. A settled window is left alone until the
  // display arrangement changes. A kept window was placed on purpose.
  private enum State: Equatable {
    case fresh(until: TimeInterval, returns: Int)
    case owed(until: TimeInterval, retry: TimeInterval, returns: Int)
    case settled
    case kept
  }
  private var observed = [ID: State]()
  private var layout = [CGDirectDisplayID: CGRect]()
  static let settle: TimeInterval = 2
  static let patience: TimeInterval = 30
  static let attempts = 3

  mutating func begin(_ screens: [CGDirectDisplayID: CGRect]) {
    if screens != layout {
      layout = screens
      observed = observed.filter { $0.value == .kept }
    }
  }

  mutating func shouldReturn(_ id: ID, virtual: Bool, now: TimeInterval,
                             explicit: Bool) -> Bool {
    if explicit {
      observed[id] = .kept
      return false
    }
    switch observed[id] ?? .fresh(until: now + Self.settle, returns: 0) {
    case .settled, .kept:
      return false
    case .fresh(let until, let returns):
      guard now <= until else {
        observed[id] = .settled
        return false
      }
      guard virtual else {
        observed[id] = .fresh(until: until, returns: returns)
        return false
      }
      observed[id] = .owed(until: now + Self.patience, retry: now, returns: returns)
      return true
    case .owed(let until, let retry, let returns):
      guard virtual, now <= until else {
        observed[id] = .settled
        return false
      }
      guard now >= retry else { return false }
      // Check every pass at first, then about once a second, so a busy app's
      // Accessibility timeouts cannot stall the preview.
      let early = until - now > Self.patience - Self.settle
      observed[id] = .owed(until: until, retry: early ? now : now + 1, returns: returns)
      return true
    }
  }

  // The window was sent back. Watch briefly in case its app restores the old frame,
  // but stop after a few rounds instead of fighting an app that insists.
  mutating func returned(_ id: ID, now: TimeInterval) {
    var count = 1
    if case .owed(_, _, let returns)? = observed[id] { count = returns + 1 }
    observed[id] = count >= Self.attempts ? .settled
      : .fresh(until: now + Self.settle, returns: count)
  }

  mutating func finish(_ live: Set<ID>) {
    observed = observed.filter { live.contains($0.key) }
  }

  mutating func keep(_ id: ID) { observed[id] = .kept }
}

final class Placement {
  private var history = PlacementHistory()
  private var sent = [(AXUIElement, TimeInterval)]()
  private var timer: Timer?
  var owns: (CGDirectDisplayID) -> Bool = { _ in false }
  // Whether an app was sent to a display on purpose, by the menu or by a request.
  var permits: (CGDirectDisplayID, String) -> Bool = { _, _ in false }
  private let defaults = UserDefaults.standard
  private var software = [CGDirectDisplayID: Bool]()
  private var guardsOthers = false

  func update() {
    timer?.invalidate()
    timer = nil
    history = PlacementHistory()
    software = [:]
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
    // Optionally treat displays that other apps created in software the same way.
    let others = defaults.bool(forKey: "otherVirtual")
    if others != guardsOthers || Set(software.keys) != Set(screens.map(\.number)) {
      guardsOthers = others
      software = Dictionary(
        uniqueKeysWithValues: screens.map { ($0.number, others && $0.isVirtual) })
    }
    let virtual = screens.filter {
      $0.number != CGMainDisplayID() && (owns($0.number) || software[$0.number] == true)
    }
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
      let host = virtual.first { WindowReturn.contains($0.bounds, frame) }
      let onPeek = host != nil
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
      if let host, let bundle = app.bundleIdentifier, permits(host.number, bundle) {
        history.keep(id)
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
      if WindowMover.move(window, to: main) { history.returned(id, now: now) }
    }
    history.finish(live)
  }
}
