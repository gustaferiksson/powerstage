import Foundation

private let WHEEL_CENTRE = Vector3(DRIVER_X, 0.7, 0.64)
private let WHEEL_TILT = 0.4
private let STEERING_RATIO = 4.5
private let GRIP_ANGLE = 0.5
private let GRIP_LIMIT = 0.5
private let FLAT_REACH = 0.122
private let HANDBRAKE = Vector3(0.085, 0.36, 0.76)
private let HANDBRAKE_GRIP = 0.38
private let SHIFTER = Vector3(0.002, 0.36, 0.8)
private let AROUND_X = Vector3(1, 0, 0)
private let AROUND_Z = Vector3(0, 0, 1)

private struct Hand {
  let side: Double
  let hand = Node()
  let forearm = Node()
  let elbow: Vector3

  init(_ side: Double, shift: Vector3, glove: StandardMaterial, sleeve: StandardMaterial) {
    self.side = side
    elbow = Vector3(DRIVER_X + side * 0.25, 0.52, 0.16) + shift
    hand.add(Mesh(buildGlove(side), glove))
    forearm.add(Mesh(buildSleeve(), sleeve))
  }

  func place(_ position: Vector3, tilt: Double, turn: Double) {
    let wrist = Vector3(side * WRIST.x, WRIST.y, WRIST.z).rotated(around: AROUND_Z, by: turn).rotated(around: AROUND_X, by: tilt)
    hand.position = position
    hand.rotation = Euler(x: tilt, y: 0, z: turn, order: .yxz)
    forearm.position = wrist + position
    let reach = (forearm.position - elbow).normalized
    forearm.rotation = Euler(x: -asin(reach.y), y: atan2(reach.x, reach.z), z: 0, order: .yxz)
  }
}

public final class Cockpit {
  private let car: Car
  private let root = Node()
  private let instruments: Instruments
  private let shift: Vector3
  private let flatReach: Double
  private let wheel = Node()
  private let handbrake = Node()
  private let shifter = Node()
  private let hands: [Hand]
  private var clock = 0.0
  private var pull = 0.0
  private var gear = 1
  private var gearChange = 0.0

  public init(_ car: Car) {
    self.car = car
    let look = car.cabin
    shift = look.eye - DRIVER_EYE
    instruments = look.isClassic ? .dials(DialCluster(maxRpm: car.maxRpm)) : .screen(CockpitDisplay(maxRpm: car.maxRpm))
    flatReach = look.isClassic ? .infinity : FLAT_REACH
    func cabin(_ color: Int, roughness: Float, metalness: Float = 0) -> StandardMaterial {
      StandardMaterial {
        $0.color = Color(hex: color)
        $0.roughness = roughness
        $0.metalness = metalness
        $0.isDoubleSided = true
        $0.variant = .cabin
      }
    }
    let trim = cabin(look.trimColor, roughness: 0.95)
    let cage = cabin(look.cageColor, roughness: 0.55)
    let carbon = cabin(0x4a4e55, roughness: 0.42)
    let suede = cabin(0x34363b, roughness: 1)
    let metal = cabin(0xb4b8bd, roughness: 0.35, metalness: 0.8)
    let red = cabin(0xc01217, roughness: 0.5)
    let yellow = cabin(0xe2b007, roughness: 0.6)
    let glove = cabin(0x54575c, roughness: 0.85)
    let sleeve = cabin(0x454952, roughness: 0.95)
    let mirror = StandardMaterial {
      $0.color = Color(hex: 0xd5dade)
      $0.roughness = 0.04
      $0.metalness = 1
    }

    instruments.node.rotation.x = 0.42
    instruments.node.position = Vector3(DRIVER_X, 0.7305, 0.8145) + shift

    let column = Node()
    column.position = WHEEL_CENTRE + shift
    column.rotation.x = WHEEL_TILT
    if look.isClassic {
      wheel.add(Mesh(buildClassicRim(), suede), Mesh(buildClassicSpokes(), metal), Mesh(buildClassicHub(), trim))
    } else {
      wheel.add(
        Mesh(buildSteeringRim(), suede),
        Mesh(buildSpokes(), carbon),
        Mesh(buildSteeringRimMark(), yellow),
        Mesh(buildButtons([[0.082, 0.01], [-0.082, 0.01], [0.032, -0.018]]), red),
        Mesh(buildButtons([[0.108, 0.008], [-0.108, 0.008], [-0.032, -0.018], [0.032, 0.022]]), yellow)
      )
    }
    column.add(wheel)

    handbrake.position = HANDBRAKE + shift
    handbrake.add(Mesh(buildLever(height: 0.44, grip: 0.12), carbon))
    shifter.position = SHIFTER + shift
    shifter.add(Mesh(buildLever(height: 0.44, grip: 0.055), metal))

    hands = [1, -1].map { [shift] in Hand($0, shift: shift, glove: glove, sleeve: sleeve) }
    let mirrors = zip(SIDES, look.mirrors).map { side, place -> Mesh in
      let glass = Mesh(createPlane(width: look.mirrorSize.x, height: look.mirrorSize.y).rotateY(.pi - side * 0.12), mirror)
      glass.position = place
      return glass
    }

    let mounts = Mesh(buildLeverMounts(), carbon)
    mounts.position = shift
    root.visible = false
    root.add(Mesh(look.buildTrim(), trim), Mesh(look.buildCage(), cage), mounts, instruments.node, column, handbrake, shifter)
    root.add(mirrors)
    for hand in hands { root.add(hand.hand, hand.forearm) }
    car.chassis.add(root)
  }

  public func setVisible(_ isVisible: Bool) {
    if root.visible == isVisible { return }
    root.visible = isVisible
    car.showInside(isVisible)
  }

  public func update(_ state: VehicleState, delta: Double, handbrake pulled: Double) {
    clock += delta
    pull += (pulled - pull) * (1 - exp(-delta * 16))
    if state.gear != gear { gearChange = jsSign(Double(gear - state.gear)) }
    gear = state.gear
    gearChange *= exp(-delta * 11)
    instruments.update(state, clock)

    let turn = -state.steerAngle * STEERING_RATIO
    wheel.rotation.z = turn
    handbrake.rotation.x = -0.08 - pull * 0.3
    shifter.rotation.x = -0.05 + gearChange * 0.16

    let held = GRIP_LIMIT * tanh(turn / GRIP_LIMIT)
    let lever = Vector3(0, HANDBRAKE_GRIP, 0).rotated(around: AROUND_X, by: handbrake.rotation.x) + HANDBRAKE + shift
    for hand in hands {
      let angle = held + hand.side * GRIP_ANGLE
      let onWheel = hand.side > 0 ? angle : angle + .pi
      let radius = min(RIM_RADIUS, flatReach / max(0.01, -sin(onWheel - turn)))
      let onRim = Vector3(cos(onWheel) * radius, sin(onWheel) * radius, 0).rotated(around: AROUND_X, by: WHEEL_TILT) + WHEEL_CENTRE + shift
      let reach = hand.side > 0 ? 0 : pull * pull * (3 - 2 * pull)
      hand.place(onRim.lerp(lever, reach), tilt: WHEEL_TILT + (handbrake.rotation.x - WHEEL_TILT) * reach, turn: angle * (1 - reach))
    }
  }
}
