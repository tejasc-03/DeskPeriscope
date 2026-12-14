import AppKit

// Run only on a disposable hosted Mac. Use our own windows so the test never
// requests permission to inspect another application.
@MainActor final class Transitions: NSObject, NSWindowDelegate {
  var entered = 0
  var exited = 0
  func windowDidEnterFullScreen(_ notification: Notification) { entered += 1 }
  func windowDidExitFullScreen(_ notification: Notification) { exited += 1 }
  func waitForEntry(_ count: Int) async {
    for _ in 0..<200 {
      if entered == count { return }
      try? await Task.sleep(nanoseconds: 100_000_000)
    }
    fatalError("Timed out waiting for full screen entry \(count)")
  }
}

@main struct ReturnWindow {
  @MainActor static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    Task { @MainActor in
      let mainID = NSScreen.primary.number
      let surface = PeekSurface(name: "Return test", width: 1280, height: 720, serial: 18442)!
      try? await Task.sleep(nanoseconds: 2_000_000_000)
      let source = NSScreen.find(surface.number)!
      let main = NSScreen.find(mainID)!
      precondition(main.number != source.number)
      @MainActor func make(_ name: String, _ offset: CGFloat) -> NSWindow {
        let w = NSWindow(contentRect: CGRect(x: source.frame.minX + offset,
          y: source.frame.minY + 90, width: 440, height: 320),
          styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false)
        w.title = name
        w.collectionBehavior = .fullScreenPrimary
        w.makeKeyAndOrderFront(nil)
        return w
      }
      let other = make("Untouched", 64)
      let video = make("Video", 580)
      let transitions = Transitions()
      video.delegate = transitions
      app.activate()
      try? await Task.sleep(nanoseconds: 800_000_000)
      // AppKit may constrain newly ordered windows to the active screen.
      other.setFrameOrigin(CGPoint(x: source.frame.minX + 64, y: source.frame.minY + 90))
      video.setFrameOrigin(CGPoint(x: source.frame.minX + 580, y: source.frame.minY + 90))
      try? await Task.sleep(nanoseconds: 500_000_000)
      let initial = other.frame
      precondition(other.screen?.number == source.number && video.screen?.number == source.number,
        "Source \(source.frame), main \(main.frame), windows \(initial), \(video.frame)")
      video.toggleFullScreen(nil)
      await transitions.waitForEntry(1)
      precondition(video.styleMask.contains(.fullScreen) && video.screen?.number == source.number)
      let operation = WindowReturn(source: source.frame, destination: main.frame,
        frame: { video.frame }, isFull: { transitions.entered > transitions.exited },
        setFull: { value in
          if video.styleMask.contains(.fullScreen) != value { video.toggleFullScreen(nil) }
          return true
        }, move: {
          video.setFrameOrigin(CGPoint(x: main.frame.midX - 220, y: main.frame.midY - 160))
          return true
        }, raise: { video.makeKeyAndOrderFront(nil) })
      if let error = await operation.run() { fatalError(error) }
      await transitions.waitForEntry(2)
      precondition(video.screen?.number == main.number && video.styleMask.contains(.fullScreen))
      precondition(other.screen?.number == source.number && other.frame == initial)
      print("Full-screen window returned to main, second window stayed put")
      video.toggleFullScreen(nil)
      try? await Task.sleep(nanoseconds: 2_000_000_000)
      surface.disconnect()
      exit(0)
    }
    app.run()
  }
}
