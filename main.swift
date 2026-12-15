import AppKit
import Carbon
import ServiceManagement

final class Command: NSMenuItem {
  let run: () -> Void
  init(_ title: String, _ block: @escaping () -> Void) {
    run = block
    super.init(title: title, action: #selector(call), keyEquivalent: "")
    target = self
  }
  required init(coder: NSCoder) { fatalError() }
  @objc func call() { run() }
}
final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
  let defaults = UserDefaults.standard
  let panel = Panel()
  var setup: SetupWindow?
  let permissions = SetupPermissions()
  var canControlPhone: Bool {
    phone && panel.isVisible && panel.message.isHidden && retryAt == nil
      && feed?.pointer?.valid() == true
  }
  var bar: NSStatusItem!
  var hotkey: EventHotKeyRef?
  var keys = [Int: EventHotKeyRef]()
  var restoring = Set<Int>()
  var retryAt: Date?
  var retryDelay: Double = 1
  var toolbarTimer: Timer?
  var trusted = false
  var interactive = false
  var currentSize = CGSize.zero
  var lastFrame = Date.distantPast
  func disableControl() {
    interactive = false
    panel.canvas.interaction = false
    panel.canvas.target = nil
  }
  var owned = [Int: PeekSurface]()
  var selected: UInt32 = 0
  var screen: NSScreen? { selected == CGMainDisplayID() ? nil : NSScreen.find(selected) }
  var phone: Bool {
    get { defaults.bool(forKey: "phone") }
    set { defaults.set(newValue, forKey: "phone") }
  }
  var feed: Feed?
  enum Transition { case windowed, entering, full, exiting }
  var transition: Transition = .windowed
  var hideAfterExit = false
  var floating: Bool { defaults.bool(forKey: "floatAcrossSpaces") }
  var pending: DispatchWorkItem?
  var timer: Timer?
  let placement = Placement()
  var moving = false
  // Desktops requested by a script or agent. Temporary ones are not restored at launch.
  var temporary = Set<Int>()
  var expiry = [Int: Timer]()
  var arrivals = [Int: (Bool) -> Void]()
  var agentReplies = [String: [String: Any]]()
  var agentPending = Set<String>()
  var lastPermission = false
  func applicationDidFinishLaunching(_ note: Notification) {
    let firstLaunch = prepareSetup()
    placement.owns = { [weak self] in self?.owns($0) == true }
    placement.permits = { [weak self] id, bundle in
      guard let self, let screen = NSScreen.find(id) else { return false }
      return self.permitted(screen).contains(bundle)
    }
    placement.update()
    trusted = WindowMover.allowed
    defaults.register(defaults: ["phone": true])
    if defaults.string(forKey: "phoneHome") == nil {
      defaults.set("slot:1", forKey: "phoneHome")
    }
    bar = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    if let button = bar.button {
      button.image = NSImage(systemSymbolName: "pip", accessibilityDescription: "DeskPeriscope")
      button.toolTip = "DeskPeriscope • Click to toggle, right-click for controls"
      button.target = self
      button.action = #selector(barClick(_:))
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    panel.delegate = self
    panel.onHide = { [weak self] in self?.hide() }
    panel.onMode = { [weak self] value in
      self?.phone = value
      self?.start()
    }
    panel.onMenu = { [weak self] v in self?.menu(v) }
    panel.onResize = { [weak self] in self?.toggleFullScreen() }
    panel.onEscape = panel.onResize
    panel.onPin = { [weak self] in self?.toggleFloating() }
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, ptr in
        var key = EventHotKeyID()
        guard let ptr, let event,
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr, key.signature == 0x5045_454B
        else { return OSStatus(eventNotHandledErr) }
        let owner = Unmanaged<Controller>.fromOpaque(ptr).takeUnretainedValue()
        if key.id == 1 { owner.togglePreview() } else { owner.switchTo(Int(key.id) - 2) }
        return noErr
      }, 1,
      [
        EventTypeSpec(
          eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      ], Unmanaged.passUnretained(self).toOpaque(), nil)
    #if PREVIEW_TEST || MONITOR_TEST || SPACE_TEST
      let modifiers = UInt32(controlKey | optionKey | cmdKey | shiftKey)
    #else
      let modifiers = UInt32(controlKey | optionKey | cmdKey)
    #endif
    let key = EventHotKeyID(signature: 0x5045_454B, id: 1)
    _ = RegisterEventHotKey(
      UInt32(kVK_ANSI_P), UInt32(cmdKey | optionKey), key, GetApplicationEventTarget(), 0, &hotkey)
    for (i, code) in [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3].enumerated() {
      var ref: EventHotKeyRef?
      let key = EventHotKeyID(signature: 0x5045_454B, id: UInt32(i + 2))
      if RegisterEventHotKey(UInt32(code), modifiers, key, GetApplicationEventTarget(), 0, &ref)
        == noErr
      {
        keys[i] = ref
      }
    }
    selectFallback()
    let saved = (defaults.array(forKey: "slots") as? [Int] ?? []).sorted()
    // A temporary desktop ends with the app. Forget its size and its apps.
    for slot in AgentRequest.slots where !saved.contains(slot) {
      defaults.removeObject(forKey: "size.\(slot)")
      setPermitted([], key: "slot:\(slot)")
    }
    for slot in saved { create(slot, show: false) }
    listenForAgents()
    NotificationCenter.default.addObserver(
      self, selector: #selector(changed), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(changed), name: NSWorkspace.didWakeNotification, object: nil)
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.poll()
    }
    style()
    if firstLaunch { presentSetup() } else if !defaults.bool(forKey: "hidden") { show() }
    #if PREVIEW_TEST
      checkPreview()
    #endif
    #if SPACE_TEST
      verifySpaces()
    #endif
    #if MONITOR_TEST
      if CommandLine.arguments.contains("--monitor-test") { test() }
    #endif
  }
  func selectFallback() {
    selected = rememberedDisplay("target")?.number ?? 0
  }
  func owns(_ id: UInt32) -> Bool { owned.values.contains { $0.number == id } }
  func choose(_ id: UInt32) {
    guard let current = NSScreen.find(id), id != CGMainDisplayID() else { return }
    selected = id
    defaults.set(displayKey(current), forKey: "target")
  }
  func style() {
    panel.toolbar(transition == .full)
    if transition == .full && toolbarTimer == nil {
      toolbarTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
        self?.panel.reveal()
      }
    } else if transition != .full {
      toolbarTimer?.invalidate()
      toolbarTimer = nil
    }
    let windowed = transition == .windowed
    let pinned = windowed && floating
    // AppKit owns the collection behavior for the duration of native full screen.
    if windowed {
      panel.level = pinned ? .floating : .normal
      panel.collectionBehavior =
        pinned
        ? [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        : [.managed, .fullScreenPrimary]
    }
    panel.updateButtons(
      floating: pinned, fullScreen: transition == .full,
      transitioning: transition == .entering || transition == .exiting)
    panel.ignoresMouseEvents = windowed && defaults.bool(forKey: "pass")
    if panel.ignoresMouseEvents { disableControl() }
  }
  func toggleFloating() {
    guard transition == .windowed else { return }
    toggle("floatAcrossSpaces")
  }
  func toggleFullScreen() {
    switch transition {
    case .windowed:
      panel.level = .normal
      panel.collectionBehavior = [.managed, .fullScreenPrimary]
      panel.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
      transition = .entering
    case .full: transition = .exiting
    default: return
    }
    style()
    panel.toggleFullScreen(nil)
  }
  func windowWillEnterFullScreen(_ notification: Notification) {
    transition = .entering
    style()
  }
  func windowDidEnterFullScreen(_ notification: Notification) {
    transition = .full
    style()
    if hideAfterExit { DispatchQueue.main.async { self.hide() } }
  }
  func windowWillExitFullScreen(_ notification: Notification) {
    transition = .exiting
    style()
  }
  func windowDidExitFullScreen(_ notification: Notification) { finishExit() }
  func windowDidFailToEnterFullScreen(_ window: NSWindow) { finishExit() }
  func windowDidFailToExitFullScreen(_ window: NSWindow) {
    hideAfterExit = false
    transition = .full
    style()
  }
  func finishExit() {
    transition = .windowed
    style()
    if phone && defaults.object(forKey: "fitPhone") as? Bool != false { panel.fit(currentSize) }
    if hideAfterExit {
      hideAfterExit = false
      // AppKit finishes ordering the restored window after the delegate callback.
      DispatchQueue.main.async { self.hide() }
    }
  }
  func toggle(_ key: String) {
    defaults.set(!defaults.bool(forKey: key), forKey: key)
    style()
  }
  @objc func barClick(_ sender: NSStatusBarButton) {
    if NSApp.currentEvent?.type == .rightMouseUp
      || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    {
      menu(sender)
    } else {
      togglePreview()
    }
  }
  func togglePreview() { if panel.isVisible { hide() } else { show() } }
  func show() {
    if permissions.needsInstallation { presentSetup(); return }
    if setup != nil { dismissSetup() }
    defaults.set(false, forKey: "hidden")
    if transition == .windowed
      && !NSScreen.screens.contains(where: {
        !owns($0.number) && $0.visibleFrame.intersection(panel.frame).width >= 220
      })
    {
      panel.setFrameOrigin(CGPoint(x: 60, y: 80))
    }
    if floating {
      panel.orderFrontRegardless()
    } else {
      panel.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
    }
    start()
  }
  func hide() {
    guard transition == .windowed else {
      hideAfterExit = true
      if transition == .full { toggleFullScreen() }
      return
    }
    disableControl()
    retryAt = nil
    feed?.stop()
    feed = nil
    panel.orderOut(nil)
    defaults.set(true, forKey: "hidden")
  }
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    hide()
    return false
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if setup?.isVisible == true { presentSetup() } else { show() }
    return true
  }
  func start() {
    retryAt = nil
    currentSize = .zero
    disableControl()
    if !phone { panel.lastWide = nil }
    feed?.stop()
    feed = nil
    guard panel.isVisible else { return }
    panel.mode.selectedSegment = phone ? 0 : 1
    panel.heading.stringValue =
      phone ? "iPhone Mirroring" : screen?.localizedName ?? "DeskPeriscope"
    panel.detailLabel.stringValue =
      phone
      ? "Window only"
      : screen.map { "\(Int($0.frame.width)) × \(Int($0.frame.height))" } ?? "No display"
    if !phone && screen == nil {
      panel.status("Create a desktop or select a display in the menu.", "Create desktop") {
        [weak self] in self?.createNext()
      }
      return
    }
    lastPermission = CGPreflightScreenCaptureAccess()
    if !lastPermission {
      disableControl()
      panel.status(
        "Turn on DeskPeriscope in Screen & System Audio Recording. Quit and reopen the app if prompted.",
        "Allow screen access"
      ) { [weak self] in self?.requestScreen() }
      return
    }
    let f = Feed()
    feed = f
    panel.status("Connecting…")
    panel.contentView?.layoutSubtreeIfNeeded()
    f.video.frame = panel.canvas.bounds
    f.video.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
    f.video.videoGravity = .resizeAspect
    panel.canvas.layer?.addSublayer(f.video)
    f.stats = { [weak self, weak f] size, fps in
      guard let self, let f, self.feed === f else { return }
      self.lastFrame = Date()
      self.currentSize = size
      let speed = fps > 0 ? " · " + String(Int(fps.rounded())) + " fps" : ""
      let state = self.interactive ? " · Control" : ""
      self.panel.detailLabel.stringValue =
        "\(Int(size.width)) × \(Int(size.height))" + speed + state
      if self.phone && self.transition == .windowed
        && self.defaults.object(forKey: "fitPhone") as? Bool != false
      {
        self.panel.fit(size)
      }
    }
    f.report = { [weak self, weak f] text in
      guard let self, let f, self.feed === f else { return }
      if text.isEmpty {
        self.retryDelay = 1
        self.panel.canvas.target = f.pointer
        self.panel.status("")
      } else {
        self.disableControl()
        f.stop()
        self.feed = nil
        self.retryAt = Date().addingTimeInterval(self.retryDelay)
        self.retryDelay = min(20, self.retryDelay * 2)
        self.panel.detailLabel.stringValue = "Reconnecting…"
        if self.phone && text == Feed.missingPhone {
          self.panel.status(
            "Open iPhone Mirroring and connect your iPhone. The preview will resume automatically.",
            "Open iPhone Mirroring"
          ) { [weak self] in self?.openMirroring() }
        } else {
          self.panel.status(text, "Retry now") { [weak self] in self?.start() }
        }
      }
    }
    f.start(id: selected, phone: phone)
  }
  @objc func changed() {
    pending?.cancel()
    let item = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.selectFallback()
      self.savePositions()
      if self.panel.isVisible && (self.transition == .windowed || self.transition == .full) {
        self.start()
      }
    }
    pending = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: item)
  }
  func poll() {
    if setup?.isVisible == true { setup?.refresh() }
    let hasAccess = WindowMover.allowed
    if hasAccess != trusted {
      trusted = hasAccess
      if !trusted { disableControl() }
      if trusted && phone && panel.isVisible && lastPermission { start() }
    }
    if panel.isVisible {
      if let at = retryAt {
        if Date() >= at { start() }
      } else if phone && feed?.needsRefresh() == true {
        start()
      } else if feed != nil && panel.message.isHidden && Date().timeIntervalSince(lastFrame) > 3 {
        panel.detailLabel.stringValue =
          "\(Int(currentSize.width)) × \(Int(currentSize.height)) · Idle"
      }
    }
    if panel.isVisible && !lastPermission && CGPreflightScreenCaptureAccess() { start() }
    guard !returningWindow, defaults.bool(forKey: "auto"), WindowMover.allowed, let dest = phoneHome,
      dest.number != CGMainDisplayID()
    else { return }
    guard
      let app = NSRunningApplication.runningApplications(withBundleIdentifier: WindowMover.phone)
        .first
    else { return }
    _ = WindowMover.moveFirst(app, to: dest, onlyIfOutside: true)
  }
  func notice(_ text: String) {
    if !panel.isVisible { show() }
    disableControl()
    retryAt = nil
    feed?.stop()
    feed = nil
    panel.status(text, "Back to preview") { [weak self] in self?.start() }
  }
  func createNext() {
    guard let n = AgentRequest.slots.first(where: { owned[$0] == nil }) else { return }
    create(n, show: true)
  }
  func saveSlots() {
    defaults.set(owned.keys.filter { !temporary.contains($0) }.sorted(), forKey: "slots")
  }
  // A size requested for this slot, or the standard desktop.
  func displaySize(_ slot: Int) -> (width: Int, height: Int) {
    guard let size = defaults.array(forKey: "size.\(slot)") as? [Int], size.count == 2,
      AgentRequest.widths.contains(size[0]), AgentRequest.heights.contains(size[1])
    else { return AgentRequest.defaultSize }
    return (size[0], size[1])
  }
  // `done` reports whether the display connected. A caller that passes it gets no alerts.
  func create(
    _ slot: Int, show: Bool, temporary temp: Bool = false, done: ((Bool) -> Void)? = nil
  ) {
    guard AgentRequest.slots.contains(slot), owned[slot] == nil else {
      done?(false)
      return
    }
    #if MONITOR_TEST
      let name = "DeskPeriscope test \(slot)"
    #else
      let name = "Peek Desktop \(slot)"
    #endif
    let size = displaySize(slot)
    guard
      let surface = PeekSurface(
        name: name, width: Int32(size.width), height: Int32(size.height),
        serial: Int32(displaySerialBase + slot))
    else {
      if let done {
        done(false)
      } else {
        notice("macOS could not create a virtual monitor. Existing displays are still available.")
      }
      return
    }
    restoring.insert(slot)
    owned[slot] = surface
    if temp { temporary.insert(slot) }
    arrivals[slot] = done
    saveSlots()
    let id = surface.number
    waitForDisplay(slot: slot, id: id, reveal: show, attempts: 20)
  }
  func waitForDisplay(slot: Int, id: UInt32, reveal: Bool, attempts: Int) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
      guard let self, self.owned[slot]?.number == id else { return }
      guard NSScreen.find(id) != nil else {
        if attempts > 1 {
          self.waitForDisplay(slot: slot, id: id, reveal: reveal, attempts: attempts - 1)
        } else {
          let quiet = self.arrivals[slot] != nil
          self.disconnect(slot)
          if !quiet {
            self.notice(
              "The virtual desktop did not appear. Choose New virtual desktop to try again.")
          }
        }
        return
      }
      self.restoring.remove(slot)
      if self.restoring.isEmpty { self.restorePositions() }
      self.arrivals.removeValue(forKey: slot)?(true)
      if reveal {
        self.choose(id)
        self.phone = false
        self.show()
      } else {
        self.selectFallback()
        if self.panel.isVisible && !self.phone && self.selected == id { self.start() }
      }
    }
  }
  func disconnect(_ slot: Int) {
    guard let surface = owned.removeValue(forKey: slot) else { return }
    restoring.remove(slot)
    temporary.remove(slot)
    expiry.removeValue(forKey: slot)?.invalidate()
    arrivals.removeValue(forKey: slot)?(false)
    defaults.removeObject(forKey: "size.\(slot)")
    setPermitted([], key: "slot:\(slot)")
    if selected == surface.number {
      selected = 0
      defaults.removeObject(forKey: "target")
      if !phone && panel.isVisible { start() }
    }
    surface.disconnect()
    saveSlots()
    changed()
  }
  func access(_ block: () -> Void) {
    if WindowMover.allowed {
      block()
    } else {
      requestAccessibility()
    }
  }
  private var returningWindow = false

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    guard WindowMover.allowed else {
      menu.addItem(Command("Allow Accessibility…") { self.requestAccessibility() })
      return
    }
    let choices = WindowMover.choices()
    for screen in NSScreen.screens {
      let group = choices.filter { $0.display.number == screen.number }
      guard !group.isEmpty else { continue }
      menu.addItem(.sectionHeader(title: screen.localizedName))
      for choice in group {
        menu.addItem(Command(choice.label) {
          guard !self.returningWindow else { return }
          self.access {
            self.returningWindow = true
            Task { @MainActor in
              defer { self.returningWindow = false }
              if let error = await choice.operation().run() {
                self.notice(error)
              } else if choice.app.bundleIdentifier == WindowMover.phone {
                self.defaults.set(false, forKey: "auto")
              }
            }
          }
        })
      }
    }
    if menu.items.isEmpty { menu.addItem(.sectionHeader(title: "No secondary windows found")) }
  }

  func menu(_ sender: NSView) {
    let m = NSMenu()
    func add(_ title: String, _ checked: Bool = false, _ block: @escaping () -> Void) {
      let i = Command(title, block)
      i.state = checked ? .on : .off
      m.addItem(i)
    }
    func section(_ name: String) {
      m.addItem(.separator())
      m.addItem(.sectionHeader(title: name))
    }
    add((panel.isVisible ? "Hide" : "Show") + " preview" + (hotkey == nil ? "" : "     ⌥⌘P")) {
      self.togglePreview()
    }
    if transition == .windowed {
      add("Float across Spaces", floating) { self.toggleFloating() }
      add("Click through preview", panel.ignoresMouseEvents) { self.toggle("pass") }
    }
    if panel.isVisible && (transition == .windowed || transition == .full) {
      add(transition == .full ? "Exit full screen" : "Enter full screen") {
        self.toggleFullScreen()
      }
    }
    add("Phone preview" + (keys[0] != nil ? "   ⌃⌥⌘0" : ""), phone) { self.switchTo(0) }
    if phone {
      if interactive || canControlPhone {
        add("Control iPhone · clicks, drags and scroll", interactive) {
          guard !self.interactive, self.canControlPhone else {
            self.disableControl()
            return
          }
          self.access {
            guard self.canControlPhone else { return }
            self.defaults.set(false, forKey: "pass")
            self.interactive = true
            self.panel.canvas.target = self.feed?.pointer
            self.panel.canvas.interaction = true
            self.style()
          }
        }
      }
      add("Fit window to phone", defaults.object(forKey: "fitPhone") as? Bool != false) {
        let enabled = self.defaults.object(forKey: "fitPhone") as? Bool == false
        self.defaults.set(enabled, forKey: "fitPhone")
        if enabled { self.panel.fit(self.currentSize, force: true) }
      }
    }
    add("Retry preview") { self.show() }
    if !CGPreflightScreenCaptureAccess() { add("Allow screen access…") { self.requestScreen() } }
    if !WindowMover.allowed {
      add("Allow Accessibility for zoom and control…") { self.requestAccessibility() }
    }
    section("Desktops")
    add("Keep new windows off Peek", defaults.bool(forKey: "physicalWindows")) {
      self.access {
        self.defaults.set(!self.defaults.bool(forKey: "physicalWindows"), forKey: "physicalWindows")
        self.placement.update()
      }
    }
    if defaults.bool(forKey: "physicalWindows") {
      add("Also guard other apps’ virtual displays", defaults.bool(forKey: "otherVirtual")) {
        self.defaults.set(!self.defaults.bool(forKey: "otherVirtual"), forKey: "otherVirtual")
        self.placement.update()
      }
    }
    for s in NSScreen.screens where s.number != CGMainDisplayID() {
      let slot = owned.first(where: { $0.value.number == s.number })?.key
      let shortcut = slot.flatMap { keys[$0] != nil ? "   ⌃⌥⌘" + String($0) : nil } ?? ""
      add(s.localizedName + shortcut, !phone && selected == s.number) {
        self.choose(s.number)
        self.phone = false
        self.show()
      }
    }
    if owned.count < AgentRequest.slots.count { add("New virtual desktop") { self.createNext() } }
    if NSScreen.screens.count > 1 {
      let item = NSMenuItem(title: "Bring specific window back", action: nil, keyEquivalent: "")
      let submenu = NSMenu()
      submenu.addItem(.sectionHeader(title: "Looking for windows…"))
      submenu.delegate = self
      item.submenu = submenu
      item.isEnabled = !returningWindow
      m.addItem(item)
    }
    for n in owned.keys.sorted() { add("Disconnect Peek Desktop \(n)") { self.disconnect(n) } }
    if let dest = screen, dest.number != CGMainDisplayID() {
      section("Windows  ·  " + dest.localizedName)
      add("Use as iPhone home", phoneHome?.number == dest.number) {
        self.defaults.set(self.displayKey(dest), forKey: "phoneHome")
        self.poll()
      }
      add("Move iPhone Mirroring here") {
        self.access {
          guard
            let a = NSRunningApplication.runningApplications(
              withBundleIdentifier: WindowMover.phone
            ).first,
            WindowMover.moveFirst(a, to: dest)
          else {
            self.notice("Open iPhone Mirroring in a regular window and retry.")
            return
          }
        }
      }
      add(
        "Auto-place iPhone on " + (phoneHome?.localizedName ?? "home desktop"),
        defaults.bool(forKey: "auto")
      ) {
        if self.defaults.bool(forKey: "auto") {
          self.toggle("auto")
        } else {
          self.access {
            self.toggle("auto")
            self.poll()
          }
        }
      }
      let sub = NSMenu()
      for app in NSWorkspace.shared.runningApplications.filter({ $0.activationPolicy == .regular })
        .sorted(by: { ($0.localizedName ?? "") < ($1.localizedName ?? "") })
      {
        sub.addItem(
          Command(app.localizedName ?? "App") {
            self.access {
              if let window = WindowMover.windows(app).first, WindowMover.move(window, to: dest) {
                self.placement.allow(window)
              } else {
                self.notice("No movable window. Exit full screen and retry.")
              }
            }
          })
      }
      let item = NSMenuItem(title: "Move app window here", action: nil, keyEquivalent: "")
      item.submenu = sub
      m.addItem(item)
      add("Bring other windows back") {
        self.access { _ = WindowMover.recover(dest, exceptPhone: true) }
      }
      add("Bring all windows back") {
        self.access {
          self.defaults.set(false, forKey: "auto")
          _ = WindowMover.recover(dest)
        }
      }
    }
    section("DeskPeriscope")
    add("Setup & permissions…") { self.presentSetup() }
    add("Launch at login", SMAppService.mainApp.status == .enabled) {
      do {
        if SMAppService.mainApp.status == .enabled {
          try SMAppService.mainApp.unregister()
        } else {
          try SMAppService.mainApp.register()
        }
      } catch { self.notice(error.localizedDescription) }
    }
    add("Quit DeskPeriscope") { NSApp.terminate(nil) }
    m.popUp(
      positioning: nil, at: NSPoint(x: 0, y: sender.isFlipped ? sender.bounds.height : 0),
      in: sender)
    m.removeAllItems()
  }
  func applicationWillTerminate(_ note: Notification) {
    savePositions()
    disableControl()
    feed?.stop()
    for d in owned.values { d.disconnect() }
  }
  #if MONITOR_TEST
    func test() {
      let original = selected
      create(1, show: false)
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        guard let id = self.owned[1]?.number, let s = NSScreen.find(id) else { exit(2) }
        print("Virtual display", s.bounds, s.backingScaleFactor)
        self.disconnect(1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
          print("Removed", NSScreen.find(id) == nil, "original", original, self.selected)
          exit(NSScreen.find(id) == nil && original == self.selected ? 0 : 1)
        }
      }
    }
  #endif
}

// `DeskPeriscope display …` and `DeskPeriscope window …` talk to the running app and exit.
if let code = AgentClient.run(CommandLine.arguments) { exit(code) }
let app = NSApplication.shared
let controller = Controller()
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()
