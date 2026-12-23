import Foundation

private let HUB_HEIGHT = 0.16
private let WHEELBASE_CENTRE = 0.29
private let FRONT_AXLE = 1.563
private let REAR_AXLE = -0.982
private let HALF_TRACK = 0.79

let CHASSIS_OFFSET = Vector3(0, WHEEL_RADIUS - HUB_HEIGHT, -WHEELBASE_CENTRE)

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
  private let paint: StandardMaterial
  private let hiddenInside: [Mesh]

  fileprivate init(root: Node, body: Node, chassis: Node, wheels: [CarWheel], brakeLight: StandardMaterial, paint: StandardMaterial, hiddenInside: [Mesh]) {
    (self.root, self.body, self.chassis, self.wheels) = (root, body, chassis, wheels)
    (self.brakeLight, self.paint, self.hiddenInside) = (brakeLight, paint, hiddenInside)
  }

  func showInside(_ isInside: Bool) {
    paint.variant = .paint(isSeenFromInside: isInside)
    for mesh in hiddenInside { mesh.visible = !isInside }
  }
}

public func createCar() -> Car {
  let paint = StandardMaterial {
    $0.map = paintLivery()
    $0.roughness = 0.42
    $0.clearcoat = 0.6
    $0.clearcoatRoughness = 0.1
    $0.alphaTest = 0.5
    $0.hasAlphaToCoverage = true
    $0.isDoubleSided = true
    $0.variant = .paint(isSeenFromInside: false)
  }
  let glass = StandardMaterial {
    $0.color = Color(hex: 0x07090b)
    $0.opacity = 0.62
    $0.roughness = 0.1
    $0.clearcoat = 1
    $0.clearcoatRoughness = 0
    $0.isTransparent = true
    $0.writesDepth = false
  }

  let lamps = createLamps()
  let shell = Mesh(createShell(), paint)
  shell.castShadow = true
  let windows = Mesh(createGlass(), glass)
  let fittings = createFittings()
  let shellParts = [shell, windows] + lamps.meshes + fittings
  for mesh in shellParts { mesh.receiveShadow = true }

  let root = Node()
  let body = Node()
  let chassis = Node()
  chassis.position = CHASSIS_OFFSET
  chassis.add(shellParts)
  body.add(chassis)
  root.add(body)

  let buildWheel = createWheels()
  func mountWheel(_ side: Double, _ axle: Double) -> CarWheel {
    let steer = Node()
    let spin = Node()
    let parts = buildWheel(side)
    steer.position = Vector3(side * HALF_TRACK, WHEEL_RADIUS, axle - WHEELBASE_CENTRE)
    spin.add(parts.spinning)
    steer.add(spin)
    steer.add(parts.fixed)
    root.add(steer)
    return CarWheel(steer: steer, spin: spin)
  }
  let wheels = [mountWheel(1, FRONT_AXLE), mountWheel(-1, FRONT_AXLE), mountWheel(1, REAR_AXLE), mountWheel(-1, REAR_AXLE)]

  return Car(
    root: root, body: body, chassis: chassis, wheels: wheels, brakeLight: lamps.brakeLight,
    paint: paint, hiddenInside: [windows, fittings[1], fittings[2]]
  )
}
