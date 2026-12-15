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
    // An app too busy starting to answer Accessibility is still owed a return later.
    let slow = PlacementHistory.ID(pid: 52, number: 20)
    check(slow, 20, true, true)
    check(slow, 20.45, true, true)
    check(slow, 22.5, true, true)
    check(slow, 22.9, true, false)
    check(slow, 23.6, true, true)
    h.returned(slow, now: 23.6)
    check(slow, 24, false, false)
    check(slow, 27, true, false)
    // A window that opens on the main display and is moved later was placed on purpose.
    let moved = PlacementHistory.ID(pid: 52, number: 21)
    check(moved, 30, false, false)
    check(moved, 33, true, false)
    // An app that restores its old frame is sent back again, but only a few times.
    let stubborn = PlacementHistory.ID(pid: 53, number: 30)
    for round in 0..<PlacementHistory.attempts {
      check(stubborn, 40 + Double(round), true, true)
      h.returned(stubborn, now: 40 + Double(round))
      check(stubborn, 40.4 + Double(round), false, false)
    }
    check(stubborn, 43, true, false)
    // Patience runs out for a window that never becomes movable.
    let stuck = PlacementHistory.ID(pid: 54, number: 40)
    check(stuck, 50, true, true)
    check(stuck, 50 + PlacementHistory.patience + 1, true, false)
    check(stuck, 50 + PlacementHistory.patience + 2, true, false)
    // A desktop with no remembered position avoids real screens where it can.
    let laptop = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    let monitor = CGRect(x: 1728, y: -323, width: 3440, height: 1440)
    let foreign = CGRect(x: 1728, y: 1117, width: 1800, height: 1200)
    let first = CGRect(x: 448, y: 1117, width: 1280, height: 720)
    let wide = CGSize(width: 1600, height: 1000)
    let spot = Arrangement.origin(wide, used: [laptop, monitor, foreign, first], real: [laptop, monitor])!
    let placed = CGRect(origin: spot, size: wide)
    precondition(spot == CGPoint(x: 1728, y: 2317), "\(spot)")
    precondition(Arrangement.shared(placed, laptop) + Arrangement.shared(placed, monitor) == 0)
    precondition(Arrangement.shared(placed, foreign) == 1600)
    // With only real screens to lean on it still lands clear of them all.
    let alone = Arrangement.origin(wide, used: [laptop, monitor], real: [laptop, monitor])!
    let lone = CGRect(origin: alone, size: wide)
    precondition(laptop.intersection(lone).isEmpty && monitor.intersection(lone).isEmpty)
    precondition(Arrangement.shared(lone, laptop) + Arrangement.shared(lone, monitor) > 0)
    // Touching sides count as shared edge. Corners and gaps do not.
    precondition(Arrangement.shared(laptop, first) == 1280)
    precondition(Arrangement.shared(laptop, CGRect(x: 1728, y: 1117, width: 10, height: 10)) == 0)
    print("Placement checks passed")
  }
}
