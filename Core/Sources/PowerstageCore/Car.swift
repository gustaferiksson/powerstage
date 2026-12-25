import Foundation

public struct CarWheel {
  public let steer: Node
  public let spin: Node
}

public struct Car {
  public let root: Node
  public let body: Node
  let chassis: Node
  public let wheels: [CarWheel]
  public let brakeLight: StandardMaterial
  public let layout: CarLayout
  public let wheelRadius: Double
  let maxRpm: Double
  let cabin: Cabin
  private let paint: StandardMaterial
  private let hiddenInside: [Mesh]
  /// From the floor to the roof, as wide and long as the windows, measured from the road.
  let cabinBox: (centre: Vector3, half: Vector3)

  fileprivate init(root: Node, body: Node, chassis: Node, wheels: [CarWheel], spec: CarSpec, parts: CarBody) {
    (self.root, self.body, self.chassis, self.wheels) = (root, body, chassis, wheels)
    (brakeLight, layout, wheelRadius, maxRpm, cabin) = (parts.brakeLight, parts.layout, spec.wheelRadius, spec.maxRpm, parts.cabin)
    (paint, hiddenInside) = (parts.paint, parts.hiddenInside)
    let glass = parts.meshes[1].geometry.boundingBox
    let low = Vector3(glass.min.x, 0.25, glass.min.z)
    cabinBox = ((low + glass.max) / 2 + layout.chassisOffset, (glass.max - low) / 2)
  }

  /// The driver's eye, measured from the road.
  public var eye: Vector3 { cabin.eye + layout.chassisOffset }

  func showInside(_ isInside: Bool) {
    paint.variant = .paint(isSeenFromInside: isInside)
    for mesh in hiddenInside { mesh.visible = !isInside }
  }
}

private func buildBody(_ id: CarId, livery: Int) -> CarBody {
  switch id {
  case .golf: buildGolf(livery)
  case .volvo: buildVolvo(livery)
  case .escort: buildEscort(livery)
  case .delta: buildDelta(livery)
  case .impreza: buildImpreza(livery)
  case .quattro: buildQuattro(livery)
  case .yaris: buildYaris(livery)
  }
}

/// A livery the car does not have, from an old or newer save, gives number 0.
public func createCar(_ id: CarId, livery: Int = 0) -> Car {
  let parts = buildBody(id, livery: id.liveries.indices.contains(livery) ? livery : 0)
  let layout = parts.layout
  let spec = CarSetup(id).spec()
  // The Yaris was drawn before its physics, and the golden tests lock both.
  let (front, rear, halfTrack) = id == .yaris ? (1.273, -1.272, 0.79) : (spec.frontAxle, spec.rearAxle, spec.halfTrack)
  var wheelLook = parts.wheels
  wheelLook.radius = spec.wheelRadius
  for mesh in parts.meshes { mesh.receiveShadow = true }

  let root = Node()
  let body = Node()
  let chassis = Node()
  chassis.position = layout.chassisOffset
  chassis.add(parts.meshes)
  body.add(chassis)
  root.add(body)

  let buildWheel = createWheels(wheelLook)
  func mountWheel(_ side: Double, isFront: Bool) -> CarWheel {
    let steer = Node()
    let spin = Node()
    let wheel = buildWheel(side)
    steer.position = Vector3(side * halfTrack, spec.wheelRadius, isFront ? front : rear)
    spin.add(wheel.spinning)
    steer.add(spin)
    steer.add(wheel.fixed)
    root.add(steer)
    return CarWheel(steer: steer, spin: spin)
  }
  let wheels = [mountWheel(1, isFront: true), mountWheel(-1, isFront: true), mountWheel(1, isFront: false), mountWheel(-1, isFront: false)]

  return Car(root: root, body: body, chassis: chassis, wheels: wheels, spec: spec, parts: parts)
}
