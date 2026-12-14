import AppKit

extension Controller {
  func checkPreview() {
    func check(_ ok: Bool, _ label: String) {
      guard ok else {
        print("FAIL", label)
        exit(1)
      }
      print("PASS", label)
      fflush(stdout)
    }
    let source = CGSize(width: 400, height: 300)
    let bounds = CGRect(x: 0, y: 0, width: 800, height: 800)
    check(
      Pointer.map(CGPoint(x: 400, y: 400), canvas: bounds, source: source)
        == CGPoint(x: 200, y: 150), "coordinate transform")
    check(
      Pointer.map(CGPoint(x: 400, y: 99), canvas: bounds, source: source) == nil,
      "ignore letterboxing")
    panel.fit(CGSize(width: 610, height: 1200))
    check(panel.frame.height > panel.frame.width, "portrait sizing")
    panel.fit(CGSize(width: 1200, height: 610))
    check(panel.frame.height < panel.frame.width, "landscape sizing")
    panel.status("")
    panel.toolbar(true)
    panel.revealUntil = Date.distantPast
    panel.reveal()
    check(panel.header.isHidden, "hide controls")
    panel.toolbar(false)
    check(!panel.header.isHidden, "restore controls")
    let home = defaults.string(forKey: "phoneHome")
    if let other = NSScreen.screens.first(where: { $0.number != CGMainDisplayID() }) {
      choose(other.number)
      check(rememberedDisplay("target")?.number == other.number, "unique display identity")
    }
    defaults.set("slot:99", forKey: "target")
    selectFallback()
    check(selected == 0, "missing display does not substitute another source")
    check(defaults.string(forKey: "phoneHome") == home, "independent phone placement")
    switchTo(0)
    check(keys.count == 4, "registered shortcuts")
    func later(_ seconds: Double, _ block: @escaping () -> Void) {
      DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: block)
    }
    later(1) { [self] in
      check(retryAt != nil && !canControlPhone, "waiting for missing source")
      print("START FIXTURE")
      fflush(stdout)
      later(5) { [self] in
        check(panel.canvas.target != nil && panel.message.isHidden, "automatic reconnect")
        check(
          currentSize.width >= 400 && panel.detailLabel.stringValue.contains("×"),
          "resolution status")
        let t = panel.canvas.target!
        check(t.valid() && canControlPhone, "valid target")
        let original = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let p = CGPoint(x: 120, y: 75)
        for type in [CGEventType.leftMouseDown, .leftMouseDragged, .leftMouseUp, .scrollWheel] {
          check(t.send(type, at: p, dy: 30), "send " + String(type.rawValue))
        }
        later(0.4) { [self] in
          check(
            original == NSWorkspace.shared.frontmostApplication?.processIdentifier,
            "unchanged focus")
          interactive = true
          panel.canvas.interaction = true
          feed?.report?("Test interruption")
          check(
            feed == nil && !interactive && !canControlPhone && panel.canvas.target == nil,
            "failed stream cannot control phone")
          print("STOP FIXTURE")
          fflush(stdout)
          later(3) { [self] in
            check(!t.valid() && panel.canvas.target == nil, "detached input after source exit")
            hide()
            check(feed == nil && retryAt == nil, "hide stops recovery")
            exit(0)
          }
        }
      }
    }
  }
}
