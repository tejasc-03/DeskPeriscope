import Foundation

struct PermissionState {
  var allowed = false
  private(set) var requested = false

  enum Action { case allowed, request, settings }

  // A click never grants access. Only the operating system's preflight can do that.
  mutating func review() -> Action {
    if allowed { return .allowed }
    if requested { return .settings }
    requested = true
    return .request
  }
}

enum SetupState {
  static func needsSetup(_ defaults: UserDefaults, needsInstallation: Bool = false) -> Bool {
    // A permission change can restart the app before setup finishes. Persist the
    // decision before launch adds the same keys that identify a legacy install.
    if defaults.object(forKey: "setupComplete") == nil {
      let existing = ["phoneHome", "target", "slots", "hidden"].contains {
        defaults.object(forKey: $0) != nil
      }
      defaults.set(existing, forKey: "setupComplete")
    }
    return needsInstallation || !defaults.bool(forKey: "setupComplete")
  }

  static func needsInstallation(_ bundle: URL) -> Bool {
    // A normal writable external volume is also mounted in /Volumes.
    if bundle.pathComponents.contains("AppTranslocation") { return true }
    guard bundle.path.hasPrefix("/Volumes/") else { return false }
    return (try? bundle.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true
  }
}
