import CoreGraphics

// Print a display's size in points, read from the system rather than from the app.
let id = UInt32(CommandLine.arguments[1])!
let bounds = CGDisplayBounds(id)
print(Int(bounds.width), Int(bounds.height))
