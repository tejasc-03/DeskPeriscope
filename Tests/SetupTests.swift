import Foundation

@main struct SetupTests {
  static func main() {
    // Exercise real, isolated preferences without altering the installed app's
    // setup state or asking the Mac for any privacy permissions.
    let domain = "DeskPeriscope.SetupTests.\(UUID().uuidString)"
    let clean = UserDefaults(suiteName: domain)!
    defer { clean.removePersistentDomain(forName: domain) }
    precondition(clean.persistentDomain(forName: domain)?.isEmpty != false)
    precondition(SetupState.needsSetup(clean))
    clean.removePersistentDomain(forName: domain)
    // Opening from a disk image first must not make a clean install look like
    // a legacy app after launch writes phoneHome.
    precondition(SetupState.needsSetup(clean, needsInstallation: true))
    clean.set("slot:1", forKey: "phoneHome")
    let relaunched = UserDefaults(suiteName: domain)!
    precondition(SetupState.needsSetup(relaunched))
    relaunched.set(true, forKey: "setupComplete")
    precondition(!SetupState.needsSetup(relaunched))
    precondition(SetupState.needsSetup(relaunched, needsInstallation: true))
    precondition(!SetupState.needsSetup(relaunched))
    clean.removeObject(forKey: "setupComplete")
    precondition(!SetupState.needsSetup(clean))  // Previous release without a setup flag.

    var screen = PermissionState()
    var controls = PermissionState()
    precondition(screen.review() == .request)
    precondition(!screen.allowed && !controls.requested)
    precondition(screen.review() == .settings)
    screen.allowed = true
    precondition(screen.review() == .allowed)
    screen.allowed = false
    precondition(screen.review() == .settings)
    precondition(controls.review() == .request)
    let transient = URL(fileURLWithPath: "/private/var/tmp/AppTranslocation/UUID/d/Test.app")
    precondition(SetupState.needsInstallation(transient))
    precondition(!SetupState.needsInstallation(URL(fileURLWithPath: "/Applications/Test.app")))
    print("Fresh setup, permission fallback and upgrade checks passed")
  }
}
