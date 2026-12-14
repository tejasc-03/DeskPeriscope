import AppKit
import SwiftUI

/// Request access only when the user chooses a feature that needs it.
private final class SetupPermissions: ObservableObject {
  @Published var screen = false
  @Published var accessibility = false

  func refresh() {
    let capture = CGPreflightScreenCaptureAccess()
    let controls = WindowMover.allowed
    if screen != capture { screen = capture }
    if accessibility != controls { accessibility = controls }
  }
}

private struct SetupContent: View {
  @ObservedObject var access: SetupPermissions
  let shortcut: Bool
  let canCreate: Bool
  let reviewScreen: () -> Void
  let reviewAccessibility: () -> Void
  let finish: (_ create: Bool) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack(spacing: 14) {
        Image(nsImage: NSApp.applicationIconImage)
          .resizable().frame(width: 68, height: 68)
        VStack(alignment: .leading, spacing: 5) {
          Text("DeskPeriscope").font(.system(size: 26, weight: .bold))
          Text("Keep a virtual desktop or iPhone Mirroring in view while you work.")
            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
      GroupBox {
        VStack(spacing: 14) {
          permission(
            "Screen Recording", symbol: "rectangle.on.rectangle",
            text: "Required for live previews. Video stays on this Mac. Audio is off.",
            allowed: access.screen, action: reviewScreen)
          Divider()
          permission(
            "Accessibility", symbol: "cursorarrow.click",
            text:
              "Optional. Move windows, enlarge iPhone Mirroring or control the phone from your preview.",
            allowed: access.accessibility, action: reviewAccessibility)
        }.padding(12)
      }
      if !access.screen {
        Text(
          "In System Settings, turn on DeskPeriscope under Screen & System Audio Recording. Choose Quit & Reopen if prompted."
        )
        .fixedSize(horizontal: false, vertical: true)
      } else if !access.accessibility {
        Text(
          "To enable window controls, turn on DeskPeriscope under Accessibility or Device Control and Data Access. You can skip this for viewing."
        )
        .fixedSize(horizontal: false, vertical: true)
      }
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Image(systemName: "pip").foregroundStyle(.secondary)
        Text(
          shortcut
            ? "Press ⌥⌘P to show or hide the preview. Right-click the menu bar icon for controls."
            : "Click the menu bar icon to show or hide the preview. Right-click for controls."
        )
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        Spacer()
        if canCreate {
          Button("New virtual desktop") { finish(true) }
        }
        Button("Open preview") { finish(false) }.keyboardShortcut(.defaultAction)
      }.controlSize(.large)
    }
    .padding(.horizontal, 28).padding(.bottom, 26).padding(.top, 8)
    .frame(width: 500)
  }

  private func permission(
    _ title: String, symbol: String, text: String, allowed: Bool,
    action: @escaping () -> Void
  ) -> some View {
    HStack(spacing: 12) {
      Image(systemName: symbol).font(.title2).foregroundStyle(.tint).frame(width: 26)
      VStack(alignment: .leading, spacing: 3) {
        Text(title).fontWeight(.semibold)
        Text(text).font(.callout).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      if allowed {
        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
      } else {
        Button("Review…", action: action)
          .accessibilityLabel("Review \(title) access")
      }
    }
  }
}

final class SetupWindow: NSWindow {
  private let permissions = SetupPermissions()

  init(controller: Controller) {
    let content = SetupContent(
      access: permissions, shortcut: controller.hotkey != nil,
      canCreate: controller.owned.count < 3,
      reviewScreen: { [weak controller] in controller?.requestScreen() },
      reviewAccessibility: { [weak controller] in controller?.requestAccessibility() },
      finish: { [weak controller] create in
        guard let controller else { return }
        controller.dismissSetup()
        if create { controller.createNext() } else { controller.show() }
      })
    permissions.refresh()
    let host = NSHostingController(rootView: content)
    host.view.layoutSubtreeIfNeeded()
    super.init(
      contentRect: NSRect(origin: .zero, size: host.view.fittingSize),
      styleMask: [.titled, .closable], backing: .buffered, defer: false)
    contentViewController = host
    host.view.layoutSubtreeIfNeeded()
    setContentSize(host.view.fittingSize)
    title = "Set up DeskPeriscope"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isReleasedWhenClosed = false
    collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
  }

  func refresh() { permissions.refresh() }
}

extension Controller {
  func prepareSetup() -> Bool {
    #if PREVIEW_TEST || MONITOR_TEST || SPACE_TEST
      return false
    #else
      // Older releases persisted these settings before the setup screen existed.
      // Persist a pending setup before macOS can restart us to apply permission.
      if defaults.object(forKey: "setupComplete") == nil {
        let existing = ["phoneHome", "target", "slots", "hidden"].contains {
          defaults.object(forKey: $0) != nil
        }
        defaults.set(existing, forKey: "setupComplete")
      }
      return !defaults.bool(forKey: "setupComplete")
    #endif
  }

  func presentSetup() {
    disableControl()
    if setup?.isVisible == false { setup = nil }
    let window = setup ?? SetupWindow(controller: self)
    setup = window
    // Keep setup reachable even if the last active screen was a virtual desktop.
    let area = NSScreen.primary.visibleFrame
    window.setFrameOrigin(
      NSPoint(
        x: area.midX - window.frame.width / 2,
        y: area.midY - window.frame.height / 2))
    window.refresh()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  func dismissSetup() {
    defaults.set(true, forKey: "setupComplete")
    setup?.close()
    setup = nil
  }

  func requestAccessibility() {
    if !requestedAccessibility {
      requestedAccessibility = true
      WindowMover.request()
    } else if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    {
      NSWorkspace.shared.open(url)
    }
  }

  func openMirroring() {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: WindowMover.phone)
    else {
      notice(
        "iPhone Mirroring is unavailable. Check that this Mac supports it or switch to Display.")
      return
    }
    NSWorkspace.shared.openApplication(at: url, configuration: .init()) { [weak self] _, error in
      DispatchQueue.main.async {
        guard let self, self.phone, self.panel.isVisible, self.retryAt != nil else { return }
        if let error { self.notice(error.localizedDescription) } else { self.start() }
      }
    }
  }
}
