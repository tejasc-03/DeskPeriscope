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
  // A display another app created in software. AirPlay and Sidecar screens are excluded:
  // someone is looking at those.
  var isVirtual: Bool {
    guard let info = Self.displayInfo?(number)?.takeRetainedValue() as? [String: Any] else {
      return false
    }
    func flag(_ key: String) -> Bool { (info[key] as? NSNumber)?.boolValue == true }
    return flag("kCGDisplayIsVirtualDevice") && !flag("kCGDisplayIsAirPlay")
  }
  static func find(_ id: UInt32) -> NSScreen? { screens.first { $0.number == id } }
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
