import AppKit

extension Controller {
  func verifySpaces() {
    guard owned.isEmpty else { fatalError("Use the isolated test executable") }
    let original = NSScreen.screens.map(\.number).sorted()
    defaults.removeObject(forKey: "floatAcrossSpaces")
    style()
    show()
    func check(_ ok: Bool, _ name: String) {
      guard ok else {
        print("FAIL", name, panel.collectionBehavior.rawValue, panel.styleMask.rawValue, transition)
        exit(1)
      }
      print("PASS", name)
    }
    func checkNormal() {
      check(
        panel.level == .normal && panel.collectionBehavior.contains(.fullScreenPrimary)
          && !panel.collectionBehavior.contains(.canJoinAllSpaces), "Normal stays in one Space")
    }
    func checkFloat() {
      check(
        panel.level == .floating
          && panel.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary]),
        "Floating follows Spaces")
    }
    func after(_ task: @escaping () -> Void) {
      DispatchQueue.main.asyncAfter(deadline: .now() + 2.3, execute: task)
    }
    after { [self] in
      checkNormal()
      toggleFullScreen()
      after { [self] in
        check(transition == .full && panel.styleMask.contains(.fullScreen), "Native full screen")
        toggleFullScreen()
        after { [self] in
          check(transition == .windowed && !panel.styleMask.contains(.fullScreen), "Native exit")
          checkNormal()
          toggleFloating()
          checkFloat()
          toggleFullScreen()
          after { [self] in
            check(
              transition == .full && panel.styleMask.contains(.fullScreen)
                && !panel.collectionBehavior.contains(.canJoinAllSpaces),
              "Floating suspended for full screen")
            hide()
            after { [self] in
              check(transition == .windowed && !panel.isVisible, "Hide cleanly exits full screen")
              checkFloat()
              toggleFloating()
              checkNormal()
              check(NSScreen.screens.map(\.number).sorted() == original, "Displays unchanged")
              exit(0)
            }
          }
        }
      }
    }
  }
}
