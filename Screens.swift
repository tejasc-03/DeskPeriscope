import AppKit

extension NSScreen {
  var number: CGDirectDisplayID {
    (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! NSNumber).uint32Value
  }
  var bounds: CGRect { CGDisplayBounds(number) }
  static var primary: NSScreen { screens.first! }
  // CoreDisplay knows whether a display is software. The call is private, so resolve it
  // at run time and treat a missing symbol as "not virtual".
  private static let displayInfo: (@convention(c) (UInt32) -> Unmanaged<CFDictionary>?)? = {
    guard
      let handle = dlopen(
        "/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY),
      let symbol = dlsym(handle, "CoreDisplay_DisplayCreateInfoDictionary")
    else { return nil }
    return unsafeBitCast(symbol, to: (@convention(c) (UInt32) -> Unmanaged<CFDictionary>?).self)
  }()
  // A display created in software. AirPlay screens are excluded: someone is looking at
  // those. Other products that present a real screen this way are not told apart.
  var isVirtual: Bool {
    guard let info = Self.displayInfo?(number)?.takeRetainedValue() as? [String: Any] else {
      return false
    }
    func flag(_ key: String) -> Bool { (info[key] as? NSNumber)?.boolValue == true }
    return flag("kCGDisplayIsVirtualDevice") && !flag("kCGDisplayIsAirPlay")
  }
  static func find(_ id: UInt32) -> NSScreen? { screens.first { $0.number == id } }
}
// Where a desktop with no remembered position goes: against the arrangement, clear of every
// display, and sharing as little edge as possible with a real screen, so the pointer
// rarely wanders onto a desktop nobody can see.
enum Arrangement {
  static func shared(_ a: CGRect, _ b: CGRect) -> CGFloat {
    if a.maxX == b.minX || a.minX == b.maxX {
      return max(0, min(a.maxY, b.maxY) - max(a.minY, b.minY))
    }
    if a.maxY == b.minY || a.minY == b.maxY {
      return max(0, min(a.maxX, b.maxX) - max(a.minX, b.minX))
    }
    return 0
  }
  // `used` lists every placed display, newest last. `real` is the subset someone looks at.
  static func origin(_ size: CGSize, used: [CGRect], real: [CGRect]) -> CGPoint? {
    var best: (point: CGPoint, cost: CGFloat)?
    for anchor in used.reversed() {
      let spots = [
        CGPoint(x: anchor.minX, y: anchor.maxY), CGPoint(x: anchor.maxX, y: anchor.minY),
        CGPoint(x: anchor.minX - size.width, y: anchor.minY),
        CGPoint(x: anchor.minX, y: anchor.minY - size.height),
      ]
      for point in spots {
        let rect = CGRect(origin: point, size: size)
        guard !used.contains(where: { !$0.intersection(rect).isEmpty }) else { continue }
        let cost = real.reduce(0) { $0 + shared($1, rect) }
        if best == nil || cost < best!.cost { best = (point, cost) }
      }
    }
    return best?.point
  }
}
struct WindowMover {
  #if PREVIEW_TEST || SPACE_TEST || MONITOR_TEST
    static let phone = "local.peek.testfixture"
  #else
    static let phone = "com.apple.ScreenContinuity"
  #endif
  static var allowed: Bool { AXIsProcessTrusted() }
  static func request() {
    let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(options)
  }
  static func windows(_ app: NSRunningApplication) -> [AXUIElement] {
    var result: CFTypeRef?
    let element = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(element, 0.35)
    AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &result)
    return result as? [AXUIElement] ?? []
  }
  static func frame(_ window: AXUIElement) -> CGRect? {
    var p: CFTypeRef?
    var s: CFTypeRef?
    var point = CGPoint.zero
    var size = CGSize.zero
    guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &p) == .success,
      AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &s) == .success,
      AXValueGetValue(p as! AXValue, .cgPoint, &point),
      AXValueGetValue(s as! AXValue, .cgSize, &size),
      size.width > 45, size.height > 35
    else { return nil }
    return CGRect(origin: point, size: size)
  }
  static func move(_ window: AXUIElement, to screen: NSScreen) -> Bool {
    guard let old = frame(window) else { return false }
    let b = screen.bounds
    var point = CGPoint(
      x: max(b.minX, b.midX - old.width / 2).rounded(),
      y: max(b.minY + 36, b.midY - old.height / 2).rounded())
    guard let v = AXValueCreate(.cgPoint, &point) else { return false }
    return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, v) == .success
  }
  static func moveFirst(
    _ app: NSRunningApplication, to target: NSScreen, onlyIfOutside: Bool = false
  ) -> Bool {
    guard let w = windows(app).first, let r = frame(w) else { return false }
    if onlyIfOutside && target.bounds.contains(CGPoint(x: r.midX, y: r.midY)) { return true }
    return move(w, to: target)
  }
  static func recover(_ source: NSScreen, exceptPhone: Bool = false) -> Int {
    guard source.number != CGMainDisplayID() else { return 0 }
    var count = 0
    for a in NSWorkspace.shared.runningApplications where a.activationPolicy == .regular {
      if exceptPhone && a.bundleIdentifier == phone { continue }
      for w in windows(a) {
        guard let r = frame(w), source.bounds.contains(CGPoint(x: r.midX, y: r.midY)) else {
          continue
        }
        if move(w, to: .primary) { count += 1 }
      }
    }
    return count
  }
}
