import AppKit

@main struct PlacementTests {
  static func main() {
    let app = PlacementHistory.ID(pid: 51, number: 10)
    let other = PlacementHistory.ID(pid: 51, number: 11)
    var h = PlacementHistory()
    let screen = CGRect(x: 1728, y: 1117, width: 1280, height: 720)
    h.begin([61: screen])
    func check(_ id: PlacementHistory.ID, _ time: Double, _ onPeek: Bool, _ expected: Bool) {
      precondition(h.shouldReturn(id, virtual: onPeek, now: time, explicit: false) == expected)
    }
    check(app, 0, false, false)
    check(app, 0.5, true, true)
    h.keep(app)
    check(app, 1, true, false)
    check(other, 1, true, true)
    check(other, 2, false, false)
    h.finish([app, other])
    check(other, 5, true, false)
    h.finish([app])
    check(other, 6, true, true)
    h.begin([61: screen.offsetBy(dx: 500, dy: 0)])
    check(app, 8, true, false)
    check(other, 9, true, true)
    precondition(!h.shouldReturn(app, virtual: true, now: 8, explicit: true))
    check(app, 9, true, false)
    print("Placement checks passed")
  }
}
