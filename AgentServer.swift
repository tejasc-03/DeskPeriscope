import AppKit

// The app's side of the requests in AgentCommand.swift. Nothing here shows the preview,
// activates the app or raises an alert: a request must never take over the screen.
extension Controller {
  func listenForAgents() {
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(agentRequest(_:)), name: AgentRequest.request, object: nil,
      suspensionBehavior: .deliverImmediately)
  }

  @objc func agentRequest(_ note: Notification) {
    guard let id = note.object as? String, let args = note.userInfo?["args"] as? [String] else {
      return
    }
    // The client repeats a request until it hears back. Answer each one once.
    if let done = agentReplies[id] {
      post(id, done)
      return
    }
    guard agentPending.insert(id).inserted else { return }
    let finish: ([String: Any]) -> Void = { [weak self] result in
      guard let self else { return }
      self.agentPending.remove(id)
      if self.agentReplies.count > 40 { self.agentReplies.removeAll() }
      self.agentReplies[id] = result
      self.post(id, result)
    }
    do {
      switch try AgentRequest.parse(args) {
      case .list:
        finish(["displays": NSScreen.screens.map(describe)])
      case .add(let width, let height, let apps, let keep, let minutes):
        add(width: width, height: height, apps: apps, keep: keep, minutes: minutes, finish)
      case .remove(let slot):
        guard owned[slot] != nil else {
          finish(["error": "Peek Desktop \(slot) is not connected."])
          return
        }
        disconnect(slot)
        finish(["removed": slot])
      case .move(let app, let display):
        finish(move(app, to: display))
      }
    } catch {
      finish(["error": (error as? AgentError)?.message ?? "Invalid request."])
    }
  }

  private func post(_ id: String, _ result: [String: Any]) {
    DistributedNotificationCenter.default().postNotificationName(
      AgentRequest.reply, object: id,
      userInfo: ["json": AgentRequest.json(result), "ok": result["error"] == nil],
      deliverImmediately: true)
  }

  func describe(_ screen: NSScreen) -> [String: Any] {
    let slot = owned.first(where: { $0.value.number == screen.number })?.key
    let bounds = screen.bounds
    var result: [String: Any] = [
      "id": Int(screen.number), "name": screen.localizedName,
      "main": screen.number == CGMainDisplayID(), "virtual": slot != nil || screen.isVirtual,
      "x": Int(bounds.minX), "y": Int(bounds.minY), "width": Int(bounds.width),
      "height": Int(bounds.height), "apps": permitted(screen).sorted(),
    ]
    if let slot {
      result["slot"] = slot
      result["temporary"] = temporary.contains(slot)
    }
    return result
  }

  private func add(
    width: Int, height: Int, apps: [String], keep: Bool, minutes: Int?,
    _ finish: @escaping ([String: Any]) -> Void
  ) {
    // The phone's home slot stays free, or auto-placement would send the phone to this desktop.
    let home = defaults.string(forKey: "phoneHome")
    guard
      let slot = AgentRequest.slots.first(where: { owned[$0] == nil && "slot:\($0)" != home })
    else {
      finish(["error": "No Peek desktop is free. Remove one first."])
      return
    }
    defaults.set([width, height], forKey: "size.\(slot)")
    // A requested size may not fit where an earlier desktop in this slot sat.
    defaults.removeObject(forKey: "origin.\(slot)")
    setPermitted(Set(apps), key: "slot:\(slot)")
    create(slot, show: false, temporary: !keep) { [weak self] connected in
      guard let self else { return }
      guard connected, let id = self.owned[slot]?.number else {
        // Leave nothing behind for the next desktop that takes this slot.
        if self.owned[slot] == nil {
          self.defaults.removeObject(forKey: "size.\(slot)")
          self.setPermitted([], key: "slot:\(slot)")
        }
        finish(["error": "macOS could not create the virtual display."])
        return
      }
      if let minutes {
        self.expiry[slot] = Timer.scheduledTimer(
          withTimeInterval: Double(minutes) * 60, repeats: false
        ) { [weak self] _ in self?.disconnect(slot) }
      }
      // Report the position after the arrangement has settled.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
        guard let self, self.owned[slot]?.number == id, let screen = NSScreen.find(id) else {
          // The caller never learns the slot, so do not leave the display connected.
          if self?.owned[slot]?.number == id { self?.disconnect(slot) }
          finish(["error": "The virtual display disconnected before it was ready."])
          return
        }
        finish(self.describe(screen))
      }
    }
  }

  private func move(_ name: String, to display: String) -> [String: Any] {
    guard WindowMover.allowed else {
      return [
        "error":
          "DeskPeriscope needs Accessibility to move windows. Turn it on in System Settings → Privacy & Security → Accessibility."
      ]
    }
    guard let target = resolve(display) else {
      return ["error": "No display matches '\(display)'. Run 'display list' for slots and ids."]
    }
    let apps = running(name)
    guard let first = apps.first, let bundle = first.bundleIdentifier else {
      return ["error": "\(name) is not running, or it is not a regular app."]
    }
    let onMain = target.number == CGMainDisplayID()
    var moved = 0
    var present = 0
    for app in apps {
      for window in WindowMover.windows(app) {
        AXUIElementSetMessagingTimeout(window, 0.35)
        // The caller named the app, so take every window it has. Some apps, remote
        // desktop clients among them, give their main window a dialog subrole.
        guard let frame = WindowMover.frame(window),
          WindowMover.attribute(window, "AXFullScreen") != true,
          WindowMover.attribute(window, kAXMinimizedAttribute) != true
        else { continue }
        if WindowReturn.contains(target.bounds, frame) {
          if !onMain { WindowMover.fit(window, in: target) }
          placement.allow(window)
          present += 1
          continue
        }
        if !onMain { WindowMover.fit(window, in: target) }
        if WindowMover.move(window, to: target) {
          placement.allow(window)
          moved += 1
        }
      }
    }
    guard moved + present > 0 else {
      return [
        "error":
          "No movable window for \(name). Leave full screen, restore minimized windows and retry."
      ]
    }
    // The app belongs on one display at a time.
    for screen in NSScreen.screens {
      permit(first, on: screen, screen.number == target.number && !onMain)
    }
    return ["app": bundle, "moved": moved, "alreadyThere": present, "display": describe(target)]
  }

  private func resolve(_ text: String) -> NSScreen? {
    if text == "main" { return NSScreen.find(CGMainDisplayID()) }
    if text.hasPrefix("id:"), let id = UInt32(text.dropFirst(3)) { return NSScreen.find(id) }
    if let slot = Int(text), let id = owned[slot]?.number { return NSScreen.find(id) }
    return nil
  }

  private func running(_ name: String) -> [NSRunningApplication] {
    let regular = NSWorkspace.shared.runningApplications.filter {
      $0.activationPolicy == .regular && $0.processIdentifier != getpid()
    }
    let exact = regular.filter { $0.bundleIdentifier == name }
    if !exact.isEmpty { return exact }
    return regular.filter { $0.localizedName?.caseInsensitiveCompare(name) == .orderedSame }
  }

  // Apps that belong on a display, keyed like the other remembered displays. An entry is a
  // bundle identifier or an app name, so an app can be listed before it is running.
  func permitted(_ screen: NSScreen) -> Set<String> {
    guard let key = displayKey(screen),
      let saved = defaults.dictionary(forKey: "permitted")?[key] as? [String]
    else { return [] }
    return Set(saved)
  }

  func setPermitted(_ apps: Set<String>, key: String) {
    var all = defaults.dictionary(forKey: "permitted") ?? [:]
    // Drop entries for desktops that are gone. Another app's display may only be away for
    // now, so keep those unless the list has grown out of hand.
    let slots = Set(owned.keys).union(defaults.array(forKey: "slots") as? [Int] ?? [])
    let live = Set(NSScreen.screens.compactMap { displayKey($0) })
      .union(slots.map { "slot:\($0)" })
    let crowded = all.count > 32
    all = all.filter { live.contains($0.key) || (!crowded && !$0.key.hasPrefix("slot:")) }
    all[key] = apps.isEmpty ? nil : apps.sorted()
    defaults.set(all, forKey: "permitted")
  }

  func permits(_ app: NSRunningApplication, on screen: NSScreen) -> Bool {
    permitted(screen).contains { names(app, $0) }
  }

  private func names(_ app: NSRunningApplication, _ entry: String) -> Bool {
    entry == app.bundleIdentifier
      || app.localizedName?.caseInsensitiveCompare(entry) == .orderedSame
  }

  private func permit(_ app: NSRunningApplication, on screen: NSScreen, _ allowed: Bool) {
    guard let key = displayKey(screen), let bundle = app.bundleIdentifier else { return }
    var apps = permitted(screen)
    guard permits(app, on: screen) != allowed else { return }
    apps = apps.filter { !names(app, $0) }
    if allowed { apps.insert(bundle) }
    setPermitted(apps, key: key)
  }
}

extension WindowMover {
  // Shrink a window that is larger than the display it is about to move to.
  static func fit(_ window: AXUIElement, in screen: NSScreen) {
    guard let old = frame(window) else { return }
    let room = screen.visibleFrame.size
    var size = CGSize(width: min(old.width, room.width), height: min(old.height, room.height))
    guard size != old.size, let value = AXValueCreate(.cgSize, &size) else { return }
    AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
  }
}
