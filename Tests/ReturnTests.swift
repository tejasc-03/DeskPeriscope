import AppKit

@main struct ReturnTests {
  @MainActor static func main() async {
    let src = CGRect(x: -1280, y: -100, width: 1280, height: 720)
    let dst = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    var rect: CGRect? = src
    var full = true
    var steps = [String]()
    var tick = 0
    let task = WindowReturn(source: src, destination: dst, frame: { rect },
      isFull: { full }, setFull: { value in
        steps.append(value ? "enter" : "exit")
        full = value
        return true
      }, move: {
        steps.append("move")
        rect = dst
        return true
      }, raise: { steps.append("raise") }, pause: { tick += 1 })
    var result = await task.run()
    precondition(result == nil && steps == ["exit", "move", "raise", "enter"] && tick >= 23)
    steps = []
    result = await task.run()
    precondition(result != nil && steps.isEmpty)
    rect = nil
    result = await task.run()
    precondition(result != nil && steps.isEmpty)
    rect = src
    full = false
    result = await task.run()
    precondition(result == nil && steps == ["move", "raise"])
    steps = []
    rect = src
    full = true
    let failed = WindowReturn(source: src, destination: dst, frame: task.frame, isFull: task.isFull,
      setFull: task.setFull, move: { false }, raise: task.raise, pause: task.pause)
    result = await failed.run()
    precondition(result != nil && steps == ["exit", "enter"] && full)
    steps = []
    let stuck = WindowReturn(source: src, destination: dst, frame: task.frame,
      isFull: { true }, setFull: { _ in true }, move: task.move, raise: task.raise, pause: task.pause)
    result = await stuck.run()
    precondition(result != nil && steps.isEmpty)
    print("Window recovery checks passed")
  }
}
