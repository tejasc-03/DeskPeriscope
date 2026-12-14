import Foundation

@main struct PointerMappingTests {
  static func main() {
    func check(_ x: CGFloat, _ y: CGFloat, source: CGSize, expected: CGPoint?) {
      let canvas = CGRect(x: 20, y: 40, width: 800, height: 800)
      let result = Pointer.map(CGPoint(x: x, y: y), canvas: canvas, source: source)
      precondition(result == expected, "Unexpected position for (\(x), \(y)) in \(source)")
    }
    let landscape = CGSize(width: 400, height: 300)
    check(20, 740, source: landscape, expected: .zero)
    check(420, 440, source: landscape, expected: CGPoint(x: 200, y: 150))
    check(420, 741, source: landscape, expected: nil)
    check(420, 140, source: landscape, expected: nil)
    check(820, 500, source: landscape, expected: nil)

    let portrait = CGSize(width: 300, height: 400)
    check(120, 840, source: portrait, expected: .zero)
    check(420, 440, source: portrait, expected: CGPoint(x: 150, y: 200))
    check(119, 440, source: portrait, expected: nil)
    check(720, 440, source: portrait, expected: nil)
    check(420, 440, source: .zero, expected: nil)
    precondition(Pointer.map(.zero, canvas: .zero, source: landscape) == nil)
    print("Pointer mapping checks passed")
  }
}
