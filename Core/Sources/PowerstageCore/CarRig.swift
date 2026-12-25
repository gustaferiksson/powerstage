import CoreGraphics
import Foundation
import simd

let MAX_BUMP = 0.07
let MAX_DROOP = 0.11

// The 13 px canvas blur of a rectangle is a product of two error functions.
private func paintContactShadow() -> Texture {
  let (width, height) = (128, 256)
  let cover = { (pixel: Int, from: Double, to: Double) -> Double in
    let spread = 13 * 2.0.squareRoot()
    let centre = Double(pixel) + 0.5
    return (erf((centre - from) / spread) - erf((centre - to) / spread)) / 2
  }
  let rgba = (0..<height).flatMap { y in
    (0..<width).flatMap { x in [8, 14, 26, UInt8((cover(x, 26, 102) * cover(y, 30, 226) * 0.85 * 255).rounded())] }
  }
  return Texture(imageFrom(rgba: rgba, width: width, height: height))
}

public final class CarRig {
  public let root = Node()
  public let car: Car
  public private(set) var lights = CarLights()
  public private(set) var toCabin = matrix_identity_float4x4
  private let shadow: Mesh

  public init(_ id: CarId = .yaris, livery: Int = 0) {
    car = createCar(id, livery: livery)
    let size = car.layout.size
    let geometry = createPlane(width: size.width * 1.5, height: size.length * 1.2927).rotateX(-.pi / 2)
    shadow = Mesh(geometry, StandardMaterial {
      $0.map = paintContactShadow()
      $0.isUnlit = true
      $0.isTransparent = true
      $0.writesDepth = false
      $0.polygonOffset = -6
    })
    shadow.renderOrder = 2
    root.add(car.root, shadow)
    root.rotation.order = .yxz
  }

  public func update(_ state: VehicleState, origin: Vector3, isBraking: Bool) {
    root.position = Vector3(state.x - origin.x, state.y - origin.y, state.z - origin.z)
    root.rotation.y = state.yaw
    car.body.rotation = Euler(x: state.pitch, y: 0, z: state.roll)
    car.brakeLight.emissiveIntensity = isBraking ? 4 : 1.2
    let pose = Euler(x: state.pitch, y: state.yaw, z: state.roll, order: .yxz)
    let place = Matrix4(position: root.position, rotation: pose.quaternion, scale: .one)
    toCabin = (place * Matrix4(position: car.cabinBox.centre, rotation: Euler().quaternion, scale: car.cabinBox.half)).float.inverse
    lights = CarLights(place, size: car.layout.size, headlamp: car.layout.headlamp, isBraking: isBraking)

    for (wheel, parts) in zip(state.wheels, car.wheels) {
      let mount = wheel.left * state.roll - wheel.forward * state.pitch
      let travel = min(max(mount + wheel.compression - state.restCompression, -MAX_DROOP), MAX_BUMP)
      parts.steer.position.y += (car.wheelRadius + travel - parts.steer.position.y) * 0.4
      parts.steer.rotation.y = wheel.isFront ? state.steerAngle : 0
      parts.spin.rotation.x = wheel.spin.truncatingRemainder(dividingBy: .pi * 2)
    }

    let (frontLeft, frontRight, rearLeft, rearRight) = (state.wheels[0], state.wheels[1], state.wheels[2], state.wheels[3])
    let front = (frontLeft.ground + frontRight.ground) / 2
    let rear = (rearLeft.ground + rearRight.ground) / 2
    let left = (frontLeft.ground + rearLeft.ground) / 2
    let right = (frontRight.ground + rearRight.ground) / 2
    shadow.position.y = (front + rear) / 2 - state.y + 0.05
    shadow.rotation.x = -atan((front - rear) / 2.63)
    shadow.rotation.z = atan((left - right) / 1.6)
    shadow.material.opacity = Float(max(0, 0.8 - max(0, state.y - (front + rear) / 2) * 1.2))
  }

  public func park(at position: Vector3, yaw: Double, steer: Double = 0) {
    root.position = position
    root.rotation = Euler(x: 0, y: yaw, z: 0, order: .yxz)
    car.body.rotation = Euler()
    car.brakeLight.emissiveIntensity = 0.9
    for (index, parts) in car.wheels.enumerated() {
      parts.steer.position.y = car.wheelRadius
      parts.steer.rotation.y = index < 2 ? steer : 0
      parts.spin.rotation.x = 0
    }
    shadow.position.y = 0.004 - position.y
    shadow.rotation = Euler()
    shadow.material.color = Color(0.08, 0.07, 0.06)
    shadow.material.opacity = 0.92
  }

  public func unpark() {
    shadow.material.color = Color(1, 1, 1)
  }
}
