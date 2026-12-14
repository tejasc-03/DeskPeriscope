import AppKit
import ScreenCaptureKit
import SwiftUI

/// Request access only when the user chooses a feature that needs it.
final class SetupPermissions: ObservableObject {
  let needsInstallation = SetupState.needsInstallation(Bundle.main.bundleURL)
  @Published var screen = PermissionState()
  @Published var accessibility = PermissionState()

  func refresh() {
    guard !needsInstallation else { return }
    let capture = CGPreflightScreenCaptureAccess()
    let controls = WindowMover.allowed
    if screen.allowed != capture { screen.allowed = capture }
    if accessibility.allowed != controls { accessibility.allowed = controls }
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
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 14) {
        Image(nsImage: NSApp.applicationIconImage)
          .resizable().frame(width: 68, height: 68)
        VStack(alignment: .leading, spacing: 5) {
          Text("DeskPeriscope").font(.system(size: 26, weight: .bold))
          Text("Keep a virtual desktop or iPhone Mirroring in view while you work.")
            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
      if access.needsInstallation {
        Text("Install DeskPeriscope first").font(.headline)
        Text(
          "Quit this copy. Drag DeskPeriscope from the disk image into Applications, eject the disk, then open the app from Applications to review permissions."
        )
        .fixedSize(horizontal: false, vertical: true)
        Button("Open Applications") {
          NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications", isDirectory: true))
        }
      } else {
        GroupBox {
          VStack(spacing: 14) {
            permission(
              "Screen Recording", symbol: "rectangle.on.rectangle",
              text: "For live previews, enable Screen & System Audio Recording. Audio stays off.",
              state: access.screen, action: reviewScreen)
            Divider()
            permission(
              "Accessibility", symbol: "cursorarrow.click",
              text:
                "Optional for moving windows, phone zoom and control. Also called Device Control and Data Access.",
              state: access.accessibility, action: reviewAccessibility)
          }.padding(12)
        }
        if !access.screen.allowed || !access.accessibility.allowed {
          VStack(alignment: .leading, spacing: 6) {
            Text("Missing from System Settings?").fontWeight(.semibold)
            Text(
              "Copy the app path. In the permission list, click +, press ⇧⌘G, paste the path and press Return. Choose Open, then enable DeskPeriscope."
            )
            Text(
              "If already on, quit and reopen the app. Still blocked? Remove only DeskPeriscope with − and add this copy again."
            )
            .foregroundStyle(.secondary)
            HStack {
              Button("Copy App Path") {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(Bundle.main.bundleURL.path, forType: .string)
              }
              Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
              }
            }.padding(.top, 3)
          }.font(.callout).fixedSize(horizontal: false, vertical: true)
        }
      }
      if !access.needsInstallation {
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
      } else {
        HStack {
          Spacer()
          Button("Quit DeskPeriscope") { NSApp.terminate(nil) }
        }
      }
    }
    .padding(.horizontal, 28).padding(.bottom, 26).padding(.top, 8)
    .frame(width: 540)
  }

  private func permission(
    _ title: String, symbol: String, text: String, state: PermissionState,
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
      if state.allowed {
        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
      } else {
        Button(state.requested ? "Open Settings…" : "Review…", action: action)
          .accessibilityLabel(state.requested ? "Open \(title) settings" : "Review \(title) access")
      }
    }
  }
}

final class SetupWindow: NSWindow {
  private let permissions: SetupPermissions

  init(controller: Controller) {
    permissions = controller.permissions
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
      return SetupState.needsSetup(defaults, needsInstallation: permissions.needsInstallation)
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

  func requestScreen() {
    if setup?.isVisible != true { presentSetup() }
    guard !permissions.needsInstallation else { return }
    permissions.refresh()
    switch permissions.screen.review() {
    case .allowed:
      if panel.isVisible && !lastPermission { start() }
    case .settings:
      openPrivacySettings("Privacy_ScreenCapture")
    case .request:
      // Ask through the same framework as the preview, only on explicit review.
      // Enumerating sources never starts a stream. If declined, keep the manual
      // steps available without launching Settings over a system consent sheet.
      Task { @MainActor [weak self] in
        _ = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let self else { return }
        self.permissions.refresh()
        if self.permissions.screen.allowed && self.panel.isVisible && !self.lastPermission {
          self.start()
        }
      }
    }
  }

  func requestAccessibility() {
    if setup?.isVisible != true { presentSetup() }
    guard !permissions.needsInstallation else { return }
    permissions.refresh()
    switch permissions.accessibility.review() {
    case .allowed: return
    case .request: WindowMover.request()
    case .settings: openPrivacySettings("Privacy_Accessibility")
    }
  }

  private func openPrivacySettings(_ pane: String) {
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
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
