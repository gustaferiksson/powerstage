import Foundation

private let OPACITY = 0.85
private let CLEAR_WITHIN = 4.5
private let SOLID_BEYOND = 10.0

public final class GhostGlow {
  public fileprivate(set) var opacity: Float = 0
}

private struct Copier {
  let glow: GhostGlow
  var layers: [ObjectIdentifier: (mask: StandardMaterial, tinted: StandardMaterial)] = [:]
  var copies: [ObjectIdentifier: Node] = [:]

  mutating func layersFor(_ material: StandardMaterial) -> (mask: StandardMaterial, tinted: StandardMaterial) {
    if let known = layers[ObjectIdentifier(material)] { return known }
    func layer(_ glow: GhostGlow, writesDepth: Bool) -> StandardMaterial {
      StandardMaterial(copying: material) {
        $0.isTransparent = true
        $0.hasAlphaToCoverage = false
        $0.alphaTest = 0
        $0.writesDepth = writesDepth
        $0.variant = .ghost(glow)
      }
    }
    let created = (mask: layer(GhostGlow(), writesDepth: true), tinted: layer(glow, writesDepth: false))
    layers[ObjectIdentifier(material)] = created
    return created
  }

  mutating func copyTree(_ source: Node) -> Node {
    let copy = Node()
    copies[ObjectIdentifier(source)] = copy
    copy.visible = source.visible
    copy.position = source.position
    copy.rotation = Euler(x: source.rotation.x, y: source.rotation.y, z: source.rotation.z)
    if let mesh = source as? Mesh {
      let (mask, tinted) = layersFor(mesh.material)
      let (maskMesh, tintedMesh) = (Mesh(mesh.geometry, mask), Mesh(mesh.geometry, tinted))
      (maskMesh.renderOrder, tintedMesh.renderOrder) = (3, 4)
      copy.add(maskMesh, tintedMesh)
    }
    for child in source.children { copy.add(copyTree(child)) }
    return copy
  }
}

public final class GhostCar {
  public let root: Node
  private let body: Node
  private let wheels: [CarWheel]
  private let glow = GhostGlow()
  private let wheelRadius: Double

  // Copies the car as it is now, so it must come before the cockpit is added.
  public init(_ car: Car) {
    wheelRadius = car.wheelRadius
    var copier = Copier(glow: glow)
    root = copier.copyTree(car.root)
    root.rotation.order = .yxz
    root.visible = false
    func find(_ source: Node) -> Node { copier.copies[ObjectIdentifier(source)]! }
    body = find(car.body)
    wheels = car.wheels.map { CarWheel(steer: find($0.steer), spin: find($0.spin)) }
  }

  public func update(_ ghost: GhostPose?, origin: Vector3, player: Vector3, camera: Vector3) {
    root.visible = ghost != nil
    guard let ghost else { return }
    let pose = ghost.pose
    root.position = Vector3(pose.x, pose.y, pose.z) - origin
    root.rotation.y = pose.yaw
    (body.rotation.x, body.rotation.y, body.rotation.z) = (pose.pitch, 0, pose.roll)

    let nearest = min(root.position.distance(to: player), root.position.distance(to: camera))
    glow.opacity = Float(OPACITY * smoothstep(CLEAR_WITHIN, SOLID_BEYOND, nearest))
    root.visible = glow.opacity > 0

    for wheel in wheels {
      let (x, z) = (wheel.steer.position.x, wheel.steer.position.z)
      wheel.steer.position.y = wheelRadius + min(max(x * pose.roll - z * pose.pitch, -MAX_DROOP), MAX_BUMP)
      wheel.steer.rotation.y = z > 0 ? pose.steerAngle : 0
      wheel.spin.rotation.x = (ghost.rolled / wheelRadius).truncatingRemainder(dividingBy: .pi * 2)
    }
  }
}
