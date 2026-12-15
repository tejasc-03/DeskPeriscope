import AppKit

extension Controller {
  func savePositions() {
    guard restoring.isEmpty else { return }
    for (slot, surface) in owned {
      guard let s = NSScreen.find(surface.number) else { continue }
      defaults.set([Int(s.bounds.minX), Int(s.bounds.minY)], forKey: "origin.\(slot)")
    }
  }
  func restorePositions() {
    // Desktops with a remembered position go first, so a new one fits around them.
    func remembered(_ slot: Int) -> Bool { defaults.array(forKey: "origin.\(slot)") != nil }
    let slots = owned.keys.sorted { (remembered($0) ? 0 : 1, $0) < (remembered($1) ? 0 : 1, $1) }
    guard !slots.isEmpty, slots.allSatisfy({ NSScreen.find(owned[$0]!.number) != nil }) else {
      return
    }
    let others = NSScreen.screens.filter { !owns($0.number) }
    var used = others.map(\.bounds)
    let real = others.filter { !$0.isVirtual }.map(\.bounds)
    var config: CGDisplayConfigRef?
    guard CGBeginDisplayConfiguration(&config) == .success else { return }
    for slot in slots {
      let id = owned[slot]!.number
      var rect = CGDisplayBounds(id)
      if let xy = defaults.array(forKey: "origin.\(slot)") as? [Int], xy.count == 2 {
        rect.origin = CGPoint(x: xy[0], y: xy[1])
      } else if slot == 1 {
        rect.origin = CGPoint(
          x: NSScreen.primary.bounds.maxX - rect.width, y: NSScreen.primary.bounds.maxY)
      } else if let prev = used.last {
        rect.origin = CGPoint(x: prev.minX, y: prev.maxY)
      }
      if used.contains(where: { !$0.intersection(rect).isEmpty })
        || !used.contains(where: { $0.insetBy(dx: -1, dy: -1).intersects(rect) })
      {
        rect.origin =
          Arrangement.origin(rect.size, used: used, real: real)
          ?? CGPoint(x: used.map(\.maxX).max() ?? 0, y: 0)
      }
      used.append(rect)
      guard CGConfigureDisplayOrigin(config, id, Int32(rect.minX), Int32(rect.minY)) == .success
      else {
        CGCancelDisplayConfiguration(config)
        return
      }
    }
    CGCompleteDisplayConfiguration(config, .forSession)
  }
  #if MONITOR_TEST
    var displaySerialBase: Int { 98000 }
  #else
    var displaySerialBase: Int { 97000 }
  #endif

  // A human-readable display name can belong to more than one monitor.
  // Never substitute another source when a remembered monitor disappears.
  func displayKey(_ display: NSScreen) -> String? {
    if let slot = owned.first(where: { $0.value.number == display.number })?.key {
      return "slot:\(slot)"
    }
    guard let uuid = CGDisplayCreateUUIDFromDisplayID(display.number)?.takeRetainedValue() else {
      return nil
    }
    return "display:" + (CFUUIDCreateString(nil, uuid) as String)
  }
  func rememberedDisplay(_ key: String) -> NSScreen? {
    guard let saved = defaults.string(forKey: key) else { return nil }
    let matches = NSScreen.screens.filter {
      $0.number != CGMainDisplayID() && displayKey($0) == saved
    }
    return matches.count == 1 ? matches[0] : nil
  }
  var phoneHome: NSScreen? { rememberedDisplay("phoneHome") }
  func switchTo(_ n: Int) {
    if n == 0 {
      phone = true
    } else {
      guard let id = owned[n]?.number, NSScreen.find(id) != nil else {
        NSSound.beep()
        return
      }
      choose(id)
      phone = false
    }
    show()
  }
}
