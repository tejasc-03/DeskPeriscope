import AVFoundation
import AppKit
import ScreenCaptureKit

final class Feed: NSObject, SCStreamOutput, SCStreamDelegate {
  static let missingPhone = "Open iPhone Mirroring to resume the preview."
  private var deadline: DispatchWorkItem?
  private func waitForFirstFrame() {
    let item = DispatchWorkItem { [weak self] in
      self?.report?("No video arrived. Check the source and Screen Recording permission.")
    }
    deadline = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: item)
  }
  private let queue = DispatchQueue(label: "peek.frames", qos: .userInitiated)
  let video = AVSampleBufferDisplayLayer()
  private var stream: SCStream?
  private var closed = false
  private var received = false
  var report: ((String) -> Void)?
  var pointer: Pointer?
  var stats: ((CGSize, Double) -> Void)?
  private var tracking: (CGWindowID, CGRect, CGFloat)?
  private var connecting = true
  private let diagnostics = CommandLine.arguments.contains("--capture-stats")
  private var since = 0.0
  private var frames = 0
  func needsRefresh() -> Bool {
    guard !connecting, let (id, frame, scale) = tracking else { return false }
    guard
      let rows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]],
      rows.first?[kCGWindowIsOnscreen as String] as? Bool == true,
      rows.first?[kCGWindowOwnerPID as String] as? pid_t == pointer?.pid,
      let bounds = rows.first?[kCGWindowBounds as String],
      let rect = CGRect(dictionaryRepresentation: bounds as! CFDictionary)
    else { return true }
    let screen = NSScreen.screens.first { $0.bounds.contains(CGPoint(x: rect.midX, y: rect.midY)) }
    return rect != frame || (screen?.backingScaleFactor ?? scale) != scale
  }
  func start(id: UInt32, phone: Bool) {
    waitForFirstFrame()
    Task { @MainActor in
      do {
        defer { connecting = false }
        if phone { await Quality.enlarge { !self.closed } }
        guard !closed else { return }
        let content = try await SCShareableContent.excludingDesktopWindows(
          false, onScreenWindowsOnly: true)
        guard !closed else { return }
        let filter: SCContentFilter
        if phone {
          guard
            let window = content.windows.first(where: {
              $0.owningApplication?.bundleIdentifier == WindowMover.phone && $0.windowLayer == 0
                && $0.frame.width > 120 && $0.frame.height > 100
            })
          else {
            report?(Self.missingPhone)
            return
          }
          filter = SCContentFilter(desktopIndependentWindow: window)
          tracking = (window.windowID, window.frame, CGFloat(filter.pointPixelScale))
          if let pid = window.owningApplication?.processID {
            pointer = Pointer(pid: pid, id: window.windowID, bounds: window.frame)
          }
        } else {
          guard let display = content.displays.first(where: { $0.displayID == id }) else {
            report?("Display unavailable. Choose another screen.")
            return
          }
          filter = SCContentFilter(
            display: display,
            excludingApplications: content.applications.filter { $0.processID == getpid() },
            exceptingWindows: [])
        }
        let config = SCStreamConfiguration()
        let pixels = Quality.pixels(filter.contentRect.size, scale: CGFloat(filter.pointPixelScale))
        config.width = Int(pixels.width)
        config.height = Int(pixels.height)
        config.minimumFrameInterval = Quality.interval
        if diagnostics {
          NSLog(
            "Capture %dx%d at up to %d fps, AX %@", config.width, config.height,
            Quality.interval.timescale, String(WindowMover.allowed))
        }
        config.queueDepth = 3
        config.showsCursor = !phone
        config.capturesAudio = false
        let live = SCStream(filter: filter, configuration: config, delegate: self)
        try live.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        stream = live
        try await live.startCapture()
        if closed { try? await live.stopCapture() }
      } catch { if !closed { report?(error.localizedDescription) } }
    }
  }
  func stop() {
    deadline?.cancel()
    deadline = nil
    closed = true
    report = nil
    stats = nil
    stream?.stopCapture(completionHandler: nil)
    stream = nil
    video.removeFromSuperlayer()
  }
  func stream(_ stream: SCStream, didStopWithError error: Error) {
    DispatchQueue.main.async { self.report?(error.localizedDescription) }
  }
  func stream(
    _ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType
  ) {
    guard sample.isValid, sample.imageBuffer != nil, type == .screen,
      let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
        as? [[SCStreamFrameInfo: Any]],
      let raw = attachments.first?[.status] as? Int,
      SCFrameStatus(rawValue: raw) == .complete
    else { return }
    let renderer = video.sampleBufferRenderer
    if renderer.requiresFlushToResumeDecoding { renderer.flush() }
    guard renderer.isReadyForMoreMediaData else { return }
    if let a = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true)
      as? [NSMutableDictionary]
    {
      a.first?[kCMSampleAttachmentKey_DisplayImmediately] = true
    }
    renderer.enqueue(sample)
    if let buffer = sample.imageBuffer {
      let now = CACurrentMediaTime()
      if since == 0 { since = now }
      frames += 1
      if now - since >= 1 || !received {
        let size = CGSize(
          width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        let rate = received ? Double(frames) / (now - since) : 0
        DispatchQueue.main.async { self.stats?(size, rate) }
        if diagnostics && received {
          NSLog(
            "Delivered %dx%d %.1f fps", CVPixelBufferGetWidth(buffer),
            CVPixelBufferGetHeight(buffer), rate)
        }
        since = now
        frames = 0
      }
    }
    if !received {
      received = true
      DispatchQueue.main.async {
        self.deadline?.cancel()
        self.deadline = nil
        self.report?("")
      }
    }
  }
}
