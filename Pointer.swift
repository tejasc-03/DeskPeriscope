import AppKit

// Only send to a verified window of the selected process. Never move the system cursor.
struct Pointer {
  let pid: pid_t
  let id: CGWindowID
  let bounds: CGRect

  static func map(_ point: CGPoint, canvas: CGRect, source: CGSize) -> CGPoint? {
    guard source.width > 0, source.height > 0 else { return nil }
    let scale = min(canvas.width / source.width, canvas.height / source.height)
    guard scale > 0 else { return nil }
    let x = (point.x - canvas.midX) / scale + source.width / 2
    let y = (canvas.midY - point.y) / scale + source.height / 2
    guard x >= 0, x < source.width, y >= 0, y < source.height else { return nil }
    return CGPoint(x: x, y: y)
  }

  func valid() -> Bool {
    guard let rows = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]],
      let w = rows.first, w["kCGWindowOwnerPID"] as? pid_t == pid,
      w["kCGWindowIsOnscreen"] as? Bool == true,
      let raw = w["kCGWindowBounds"]
    else { return false }
    return CGRect(dictionaryRepresentation: raw as! CFDictionary) == bounds
  }

  @discardableResult func send(_ type: CGEventType, at p: CGPoint, dx: Int32 = 0, dy: Int32 = 0)
    -> Bool
  {
    guard valid() else { return false }
    let global = CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y)
    let event: CGEvent?
    if type == .scrollWheel {
      event = CGEvent(
        scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: dy, wheel2: dx,
        wheel3: 0)
    } else {
      event = NSEvent.mouseEvent(
        with: NSEvent.EventType(rawValue: UInt(type.rawValue))!,
        location: CGPoint(x: p.x, y: bounds.height - p.y), modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: Int(id), context: nil,
        eventNumber: 1, clickCount: 1, pressure: 1)?.cgEvent?.copy()
      event?.setIntegerValueField(.mouseEventClickState, value: 1)
      event?.setDoubleValueField(.mouseEventPressure, value: type == .leftMouseUp ? 0 : 1)
    }
    guard let e = event else { return false }
    e.location = global
    // macOS uses a separate top-left local point for process-targeted events.
    guard let fn = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGEventSetWindowLocation") else {
      return false
    }
    unsafeBitCast(fn, to: (@convention(c) (CGEvent, CGPoint) -> Void).self)(e, p)
    // Private window-number field, including for scroll events.
    e.setIntegerValueField(CGEventField(rawValue: 51)!, value: Int64(id))
    e.flags = []
    e.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(id))
    e.setIntegerValueField(
      .mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(id))
    e.postToPid(pid)
    return true
  }
}

final class PreviewCanvas: NSView {
  var target: Pointer? { didSet { if target == nil { releasePointer() } } }
  var interaction = false {
    didSet {
      layer?.borderColor = NSColor.systemMint.cgColor
      layer?.borderWidth = interaction ? 2 : 0
      if !interaction { releasePointer() }
    }
  }
  var active: (Pointer, CGPoint)?
  // Mirroring accepts pointer input only while active. Keep the gesture
  // bound to its window and return focus unless the user switched apps.
  private var previous: NSRunningApplication?
  private var focusedPID: pid_t?
  private var returnWork: DispatchWorkItem?
  private func focus(_ t: Pointer) -> Bool {
    guard t.valid(), let app = NSRunningApplication(processIdentifier: t.pid),
      app.bundleIdentifier == "com.apple.ScreenContinuity"
    else { return false }
    returnWork?.cancel()
    if !app.isActive {
      previous = NSWorkspace.shared.frontmostApplication
      focusedPID = t.pid
      guard app.activate(options: []) else {
        restoreFocus()
        return false
      }
      // Let the window server complete activation before the first down.
      usleep(50000)
    }
    return true
  }
  private func restoreFocus() {
    returnWork?.cancel()
    if let pid = focusedPID, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
      _ = previous?.activate(options: [])
    }
    previous = nil
    focusedPID = nil
  }
  private func finish(after delay: Double) {
    returnWork?.cancel()
    let work = DispatchWorkItem { [weak self] in self?.restoreFocus() }
    returnWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
  }
  override var mouseDownCanMoveWindow: Bool { !interaction }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { interaction }
  func mapped(_ event: NSEvent, _ source: Pointer) -> CGPoint? {
    Pointer.map(
      convert(event.locationInWindow, from: nil), canvas: bounds, source: source.bounds.size)
  }
  override func mouseDown(with event: NSEvent) {
    guard interaction, let t = target, let p = mapped(event, t) else { return }
    guard focus(t), t.send(.leftMouseDown, at: p) else {
      restoreFocus()
      return
    }
    active = (t, p)
  }
  override func mouseDragged(with event: NSEvent) {
    guard let (t, _) = active, let p = mapped(event, t) else { return }
    t.send(.leftMouseDragged, at: p)
    active = (t, p)
  }
  func releasePointer() {
    if let (t, p) = active { t.send(.leftMouseUp, at: p) }
    active = nil
    finish(after: 0.08)
  }
  override func mouseUp(with event: NSEvent) { releasePointer() }
  override func scrollWheel(with event: NSEvent) {
    guard interaction, let t = target, let p = mapped(event, t) else { return }
    guard active == nil, focus(t) else { return }
    finish(after: 0.3)
    let factor: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
    t.send(
      .scrollWheel, at: p, dx: Int32(clamping: Int((event.scrollingDeltaX * factor).rounded())),
      dy: Int32(clamping: Int((event.scrollingDeltaY * factor).rounded())))
  }
}
