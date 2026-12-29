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

/// The rear holds on until the driver starts a slide, and more so the faster the car goes.
private func mixed(poise: Double = 0.15, slideHold: Double, yawDamping: Double, counter: Double = 0.5, pressed: Double = 1.5) -> @Sendable (inout CarSpec) -> Void {
  {
    ($0.poise, $0.slideHold, $0.yawDamping, $0.assists.counter) = (poise, slideHold, yawDamping, counter)
    $0.downforce = ($0.downforce + 0.4) * pressed
  }
}

public let HANDLINGS = [
  Handling("Mix", "Holds like Planted, the handbrake slides like As now", mixed(slideHold: 4, yawDamping: 1.3)),
  Handling("Soft", "Like Mix, but slides start and end slowly", mixed(slideHold: 9, yawDamping: 2, counter: 0.3)),
  Handling("Long slides", "Like Mix, but slides are big and last", mixed(slideHold: 16, yawDamping: 0.9, counter: 0.3)),
  Handling("Loose", "Like Mix, but a quick flick can start a slide too", mixed(poise: 0.03, slideHold: 6, yawDamping: 1.2)),
  Handling("Fast grip", "Like Mix, with even more grip at speed", mixed(slideHold: 4, yawDamping: 1.3, pressed: 2.2)),
  Handling("Firm", "Like Mix, but slides stay small", mixed(poise: 0.25, slideHold: 6, yawDamping: 3)),
  Handling("As now", "The handling in the career and free play") { _ in },
  Handling("Planted", "The rear always holds on, slides end at once") {
    $0.rearGrip *= 1.25
    $0.assists.driftAngle = 0.15
  },
]
