/// A way for the cars to feel, to compare on a test drive.
public struct Handling: Sendable {
  public let name: String
  public let effect: String
  private let change: @Sendable (inout CarSpec) -> Void

  init(_ name: String, _ effect: String, _ change: @escaping @Sendable (inout CarSpec) -> Void) {
    (self.name, self.effect, self.change) = (name, effect, change)
  }

  public func applied(to spec: CarSpec) -> CarSpec {
    var spec = spec
    change(&spec)
    return spec
  }
}

public let HANDLINGS = [
  Handling("As now", "The handling in the career and free play") { _ in },
  Handling("Planted", "The rear holds on, only the handbrake makes a slide") {
    $0.rearGrip *= 1.25
    $0.assists.driftAngle = 0.15
  },
  Handling("Calm", "Slides stay small and end by themselves") {
    $0.grip *= 1.1
    $0.yawDamping = 2.5
    ($0.assists.driftAngle, $0.assists.spinGuard, $0.assists.counter) = (0.12, 1, 0.8)
  },
  Handling("Sharp", "Turns in at once and lets go sooner") {
    $0.slipPeak = 0.6
    $0.steeringRate *= 1.3
  },
  Handling("More grip", "30 % more grip, but slides as easily as now") { $0.grip *= 1.3 },
  Handling("Pressed down", "The faster you go, the harder it grips") { $0.downforce += 4 },
  Handling("On rails", "Lots of grip, sharp and calm") {
    $0.grip *= 1.45
    $0.rearGrip *= 1.15
    ($0.slipPeak, $0.yawDamping) = (0.7, 2)
    ($0.assists.driftAngle, $0.assists.spinGuard) = (0.15, 1)
  },
  Handling("Big slides", "The old tyres, which slide a lot and pull you round") {
    $0.isRealistic = false
    ($0.downforce, $0.pitching) = (0, 0.55)
    $0.assists = Assists()
    $0.assists.brakeLoose = 0.4
  },
]
