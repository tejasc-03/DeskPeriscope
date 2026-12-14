import AppKit

func draw(scale: Int) -> NSBitmapImageRep {
  let canvas = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 660 * scale, pixelsHigh: 408 * scale,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  defer { NSGraphicsContext.restoreGraphicsState() }
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: canvas)
  NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
  let navy = NSColor(srgbRed: 0.08, green: 0.11, blue: 0.29, alpha: 1)
  let teal = NSColor(srgbRed: 0.05, green: 0.47, blue: 0.52, alpha: 1)
  let lavender = NSColor(srgbRed: 0.88, green: 0.90, blue: 1, alpha: 1)
  let ice = NSColor(srgbRed: 0.86, green: 0.99, blue: 0.98, alpha: 1)
  NSGradient(colors: [lavender, .white, ice])!.draw(
    in: NSRect(x: 0, y: 0, width: 660, height: 408), angle: 25)
  func line(_ text: String, at y: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    let title = NSAttributedString(
      string: text,
      attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
      ])
    title.draw(at: NSPoint(x: (330 - title.size().width / 2).rounded(), y: y))
  }
  line("DeskPeriscope", at: 326, size: 35, weight: .bold, color: navy)
  line("Drag the app into Applications", at: 296, size: 17, weight: .medium, color: navy)
  let arrow = NSBezierPath()
  arrow.move(to: NSPoint(x: 289, y: 205))
  arrow.line(to: NSPoint(x: 370, y: 205))
  arrow.move(to: NSPoint(x: 352, y: 223))
  arrow.line(to: NSPoint(x: 370, y: 205))
  arrow.line(to: NSPoint(x: 352, y: 187))
  arrow.lineCapStyle = .round
  arrow.lineJoinStyle = .round
  arrow.lineWidth = 6
  teal.setStroke()
  arrow.stroke()
  line(
    "Eject this disk, then open DeskPeriscope from Applications.", at: 57, size: 14,
    weight: .medium, color: navy)
  canvas.size = NSSize(width: 660, height: 408)
  return canvas
}
let reps = [draw(scale: 1), draw(scale: 2)]
let data = NSBitmapImageRep.representationOfImageReps(
  in: reps, using: .tiff,
  properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue])!
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
let saved = NSBitmapImageRep.imageReps(with: data)
guard saved.count == 2, [1, 2].allSatisfy({ scale in
  saved.contains {
    $0.pixelsWide == 660 * scale && $0.pixelsHigh == 408 * scale
      && $0.size == NSSize(width: 660, height: 408)
  }
}) else { fatalError("Missing standard or Retina installer background") }
