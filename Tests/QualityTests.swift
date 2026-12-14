import CoreMedia
import Foundation

@main struct QualityTests {
  static func main() {
    func check(_ w: Int, _ h: Int, _ scale: CGFloat, _ width: Int, _ height: Int) {
      precondition(
        Quality.pixels(CGSize(width: w, height: h), scale: scale)
          == CGSize(width: width, height: height))
    }
    check(494, 266, 2, 988, 532)
    check(1279, 627, 2, 2558, 1254)
    check(3440, 1440, 1, 3440, 1440)
    check(2560, 1440, 2, 3840, 2160)
    check(320, 699, 2, 640, 1398)
    precondition(Quality.interval == CMTime(value: 1, timescale: 60))
    print("Quality checks passed")
  }
}
