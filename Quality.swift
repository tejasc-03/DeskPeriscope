import AppKit
import ScreenCaptureKit

enum Quality {
  static let interval = CMTime(value: 1, timescale: 60)
  static func pixels(_ size: CGSize, scale: CGFloat) -> CGSize {
    let factor = min(scale, 3840 / max(1, size.width))
    func even(_ n: CGFloat) -> CGFloat { max(2, floor(n * factor / 2) * 2) }
    return CGSize(width: even(size.width), height: even(size.height))
  }

  // Mirroring ignores AXSize. Invoke its own menu without sending keys or activating it.
  static func zoomIn(_ app: NSRunningApplication) -> Bool {
    func read(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
      var v: CFTypeRef?
      AXUIElementCopyAttributeValue(e, key as CFString, &v)
      return v
    }
    func children(_ e: AXUIElement) -> [AXUIElement] {
      read(e, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 0.35)
    guard let bar = read(root, kAXMenuBarAttribute),
      let view = children(bar as! AXUIElement).first(where: {
        read($0, kAXTitleAttribute) as? String == "View"
      }),
      let menu = children(view).first,
      let item = children(menu).first(where: { read($0, kAXTitleAttribute) as? String == "Zoom In" }
      ),
      read(item, kAXEnabledAttribute) as? Bool == true
    else { return false }
    return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
  }

  @MainActor static func enlarge(whileActive: () -> Bool) async {
    guard WindowMover.allowed,
      let app = NSRunningApplication.runningApplications(withBundleIdentifier: WindowMover.phone)
        .first,
      let window = WindowMover.windows(app).first,
      var rect = WindowMover.frame(window),
      let screen = NSScreen.screens.first(where: {
        $0.bounds.contains(CGPoint(x: rect.midX, y: rect.midY))
      })
    else { return }
    for _ in 0..<16 {
      guard whileActive(), rect.width < screen.bounds.width - 2,
        rect.height < screen.bounds.height - 2,
        rect.width * screen.backingScaleFactor < 3840,
        zoomIn(app)
      else { break }
      try? await Task.sleep(nanoseconds: 300_000_000)
      guard let next = WindowMover.frame(window), next.width > rect.width,
        screen.bounds.contains(CGPoint(x: next.midX, y: next.midY))
      else { break }
      rect = next
    }
  }
}
