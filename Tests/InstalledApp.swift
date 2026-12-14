import AppKit

// Only run against a disposable installation on a fresh hosted runner.
let path = CommandLine.arguments[1]
let expectSetup = CommandLine.arguments[2] == "setup"
let workspace = NSWorkspace.shared
let config = NSWorkspace.OpenConfiguration()
var launched: NSRunningApplication?
workspace.openApplication(at: URL(fileURLWithPath: path), configuration: config) { app, error in
  if let error {
    print(error)
    exit(1)
  }
  launched = app
}
func wait(_ seconds: Double, for predicate: () -> Bool) -> Bool {
  let end = Date().addingTimeInterval(seconds)
  repeat {
    RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    if predicate() { return true }
  } while Date() < end
  return false
}
guard wait(20, for: { launched?.isFinishedLaunching == true }), let app = launched,
  app.bundleURL?.resolvingSymlinksInPath() == URL(fileURLWithPath: path).resolvingSymlinksInPath()
else { fatalError("Installed app did not launch at the expected location") }
func visible() -> Bool {
  let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]] ?? []
  return windows.contains {
    guard $0["kCGWindowOwnerPID"] as? Int32 == app.processIdentifier,
      let bounds = $0["kCGWindowBounds"] as? NSDictionary,
      let rect = CGRect(dictionaryRepresentation: bounds)
    else { return false }
    return rect.width >= 450 && rect.height >= 300
  }
}
let seen = wait(expectSetup ? 10 : 3, for: visible)
let passed = seen == expectSetup && !app.isTerminated
guard app.terminate(), wait(10, for: { app.isTerminated }), passed else {
  fatalError("Unexpected window state or termination")
}
print("Installed app passed", expectSetup ? "visible setup" : "hidden launch")
