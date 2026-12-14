import AppKit

func label(_ title: String, _ size: CGFloat, _ weight: NSFont.Weight = .medium) -> NSTextField {
  let l = NSTextField(labelWithString: title)
  l.font = .systemFont(ofSize: size, weight: weight)
  l.textColor = .white
  return l
}
final class Panel: NSWindow {
  let canvas = PreviewCanvas()
  let header = NSStackView()
  var inset = [NSLayoutConstraint]()
  var immersive = false
  var revealUntil = Date.distantPast
  var lastWide: Bool?
  func toolbar(_ full: Bool) {
    if full && !immersive { revealUntil = Date().addingTimeInterval(1.5) }
    immersive = full
    reveal()
  }
  func reveal() {
    if immersive && frame.contains(NSEvent.mouseLocation)
      && NSEvent.mouseLocation.y > frame.maxY - 60
    {
      revealUntil = Date().addingTimeInterval(1.5)
    }
    let hide = immersive && Date() > revealUntil && message.isHidden
    guard header.isHidden != hide else { return }
    header.isHidden = hide
    for (c, n) in zip(inset, [48, 8, 8, 8]) { c.constant = hide ? 0 : CGFloat(n) }
    canvas.layer?.cornerRadius = hide ? 0 : 10
    contentView?.layoutSubtreeIfNeeded()
  }
  func fit(_ size: CGSize, force: Bool = false) {
    let wide = size.width > size.height
    guard !immersive, !styleMask.contains(.fullScreen), let screen = screen, size.height > 0 else {
      return
    }
    guard force || lastWide != wide else { return }
    lastWide = wide
    let area = screen.visibleFrame
    let ratio = size.width / size.height
    let width = min(
      area.width - 16, (area.height - 56) * ratio,
      wide ? max(frame.width - 16, 640) : max(minSize.width - 16, 360))
    let w = max(minSize.width, width + 16)
    let h = min(area.height, width / ratio + 56)
    let origin = CGPoint(
      x: max(area.minX, min(area.maxX - w, frame.midX - w / 2)),
      y: max(area.minY, min(area.maxY - h, frame.maxY - h)))
    setFrame(CGRect(origin: origin, size: CGSize(width: w, height: h)).integral, display: true)
  }
  let heading = label("DeskPeriscope", 13, .semibold)
  let detailLabel = label("Connecting", 11)
  let message = label("", 14)
  let action = NSButton()
  let mode = NSSegmentedControl(
    labels: ["Phone", "Display"], trackingMode: .selectOne, target: nil, action: nil)
  let indicator = NSView()
  var onMode: ((Bool) -> Void)?
  var onMenu: ((NSView) -> Void)?
  var onAction: (() -> Void)?
  var onHide: (() -> Void)?
  var onResize: (() -> Void)?
  var onPin: (() -> Void)?
  let pin = NSButton()
  let expand = NSButton()
  var onEscape: (() -> Void)?
  override func cancelOperation(_ sender: Any?) {
    if styleMask.contains(.fullScreen) { onEscape?() } else { super.cancelOperation(sender) }
  }
  func updateButtons(floating: Bool, fullScreen: Bool, transitioning: Bool) {
    let pinTitle = floating ? "Stay in this Space" : "Float across Spaces"
    pin.toolTip = pinTitle
    pin.setAccessibilityLabel(pinTitle)
    pin.contentTintColor = floating ? .systemMint : .lightGray
    pin.isEnabled = !fullScreen && !transitioning
    let title = fullScreen ? "Exit full screen" : "Enter full screen"
    let symbol =
      fullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
    expand.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
    expand.toolTip = title
    expand.setAccessibilityLabel(title)
    expand.isEnabled = !transitioning
  }
  init() {
    let area = NSScreen.primary.visibleFrame
    super.init(
      contentRect: NSRect(x: area.maxX - 562, y: area.minY + 28, width: 536, height: 346),
      styleMask: [.miniaturizable, .resizable, .fullSizeContentView, .titled, .closable],
      backing: .buffered, defer: false)
    title = "DeskPeriscope"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    appearance = NSAppearance(named: .darkAqua)
    for k in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
      standardWindowButton(k)?.isHidden = true
    }
    collectionBehavior = [.managed, .fullScreenPrimary]
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    isMovableByWindowBackground = true
    minSize = NSSize(width: 475, height: 245)
    backgroundColor = NSColor(srgbRed: 0.075, green: 0.085, blue: 0.105, alpha: 1)
    guard let root = contentView else { return }
    acceptsMouseMovedEvents = true
    header.spacing = 10
    header.orientation = .horizontal
    header.alignment = .centerY
    func icon(_ button: NSButton, _ symbol: String, _ tip: String, _ selector: Selector) {
      button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
      button.isBordered = false
      button.toolTip = tip
      button.target = self
      button.action = selector
      button.setAccessibilityLabel(tip)
      button.contentTintColor = .lightGray
      button.widthAnchor.constraint(equalToConstant: 22).isActive = true
      header.addArrangedSubview(button)
    }
    indicator.wantsLayer = true
    indicator.layer?.cornerRadius = 4
    indicator.widthAnchor.constraint(equalToConstant: 8).isActive = true
    indicator.heightAnchor.constraint(equalToConstant: 8).isActive = true
    header.addArrangedSubview(indicator)
    let titles = NSStackView(views: [heading, detailLabel])
    titles.orientation = .vertical
    titles.spacing = 1
    titles.alignment = .leading
    detailLabel.textColor = .secondaryLabelColor
    heading.lineBreakMode = .byTruncatingTail
    heading.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    header.addArrangedSubview(titles)
    header.addArrangedSubview(NSView())
    mode.target = self
    mode.action = #selector(switchSource)
    mode.segmentStyle = .rounded
    header.addArrangedSubview(mode)
    icon(pin, "pin.fill", "Always on top", #selector(togglePin))
    icon(expand, "arrow.up.left.and.arrow.down.right", "Enter full screen", #selector(grow))
    icon(NSButton(), "ellipsis.circle", "Display controls", #selector(menuClick(_:)))
    icon(NSButton(), "xmark", "Hide preview", #selector(hidePanel))
    canvas.wantsLayer = true
    canvas.layer?.backgroundColor = NSColor.black.cgColor
    canvas.layer?.cornerRadius = 10
    canvas.layer?.masksToBounds = true
    message.alignment = .center
    message.maximumNumberOfLines = 4
    message.lineBreakMode = .byWordWrapping
    action.target = self
    action.action = #selector(doAction)
    action.bezelStyle = .rounded
    let center = NSStackView(views: [message, action])
    center.orientation = .vertical
    center.spacing = 14
    for v in [canvas, header, center] {
      v.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(v)
    }
    inset = [
      canvas.topAnchor.constraint(equalTo: root.topAnchor, constant: 48),
      root.bottomAnchor.constraint(equalTo: canvas.bottomAnchor, constant: 8),
      canvas.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 8),
      root.trailingAnchor.constraint(equalTo: canvas.trailingAnchor, constant: 8),
    ]
    NSLayoutConstraint.activate(
      inset + [
        header.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
        header.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
        header.topAnchor.constraint(equalTo: root.topAnchor),
        header.heightAnchor.constraint(equalToConstant: 48),
        center.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
        center.centerYAnchor.constraint(equalTo: canvas.centerYAnchor),
        message.widthAnchor.constraint(lessThanOrEqualTo: canvas.widthAnchor, constant: -44),
      ])
    setFrameAutosaveName("PeekWindowV2")
  }
  func status(_ text: String, _ button: String = "", _ callback: (() -> Void)? = nil) {
    message.stringValue = text
    message.isHidden = text.isEmpty
    indicator.layer?.backgroundColor =
      (text.isEmpty ? NSColor.systemMint : NSColor.systemOrange).cgColor
    reveal()
    action.title = button
    action.isHidden = button.isEmpty
    onAction = callback
  }
  @objc func doAction() { onAction?() }
  @objc func switchSource() { onMode?(mode.selectedSegment == 0) }
  @objc func togglePin() { onPin?() }
  @objc func hidePanel() { onHide?() }
  @objc func grow() { onResize?() }
  @objc func menuClick(_ sender: NSButton) { onMenu?(sender) }
}
