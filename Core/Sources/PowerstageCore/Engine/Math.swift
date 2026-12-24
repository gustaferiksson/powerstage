import Foundation
import simd

public typealias Vector3 = SIMD3<Double>

extension SIMD3 where Scalar == Double {
  public var length: Double { (x * x + y * y + z * z).squareRoot() }
  public var normalized: Vector3 {
    let length = self.length
    return self * (1 / (length == 0 ? 1 : length))
  }

  public func dot(_ other: Vector3) -> Double { x * other.x + y * other.y + z * other.z }

  public func cross(_ other: Vector3) -> Vector3 {
    Vector3(y * other.z - z * other.y, z * other.x - x * other.z, x * other.y - y * other.x)
  }

  public func distance(to other: Vector3) -> Double { (self - other).length }
  public func lerp(_ other: Vector3, _ amount: Double) -> Vector3 { self + (other - self) * amount }

  public func applying(_ matrix: Matrix4) -> Vector3 {
    let moved = matrix * SIMD4(x, y, z, 1)
    return Vector3(moved.x, moved.y, moved.z)
  }

  public func rotated(around axis: Vector3, by angle: Double) -> Vector3 {
    applying(Matrix4(position: .zero, rotation: Quaternion(axis: axis, angle: angle), scale: .one))
  }
}

public struct Quaternion: Equatable {
  public var x = 0.0
  public var y = 0.0
  public var z = 0.0
  public var w = 1.0

  public init(x: Double, y: Double, z: Double, w: Double) {
    (self.x, self.y, self.z, self.w) = (x, y, z, w)
  }

  public init(axis: Vector3, angle: Double) {
    let sine = sin(angle / 2)
    (x, y, z, w) = (axis.x * sine, axis.y * sine, axis.z * sine, cos(angle / 2))
  }

  public init(from: Vector3, to: Vector3) {
    let axis = from.cross(to)
    let w = from.dot(to) + 1
    let length = (axis.x * axis.x + axis.y * axis.y + axis.z * axis.z + w * w).squareRoot()
    self.init(x: axis.x / length, y: axis.y / length, z: axis.z / length, w: w / length)
  }

  public func premultiplied(by a: Quaternion) -> Quaternion {
    Quaternion(
      x: a.x * w + a.w * x + a.y * z - a.z * y,
      y: a.y * w + a.w * y + a.z * x - a.x * z,
      z: a.z * w + a.w * z + a.x * y - a.y * x,
      w: a.w * w - a.x * x - a.y * y - a.z * z
    )
  }
}

public struct Euler: Equatable {
  public enum Order { case xyz, yxz }

  public var x = 0.0
  public var y = 0.0
  public var z = 0.0
  public var order = Order.xyz

  public init(x: Double = 0, y: Double = 0, z: Double = 0, order: Order = .xyz) {
    (self.x, self.y, self.z, self.order) = (x, y, z, order)
  }

  public var quaternion: Quaternion {
    let aroundX = Quaternion(axis: Vector3(1, 0, 0), angle: x)
    let aroundY = Quaternion(axis: Vector3(0, 1, 0), angle: y)
    let aroundZ = Quaternion(axis: Vector3(0, 0, 1), angle: z)
    return order == .xyz
      ? aroundZ.premultiplied(by: aroundY).premultiplied(by: aroundX)
      : aroundZ.premultiplied(by: aroundX).premultiplied(by: aroundY)
  }
}

public typealias Matrix4 = simd_double4x4

extension simd_double4x4 {
  public init(position: Vector3, rotation: Quaternion, scale: Vector3) {
    let (x, y, z, w) = (rotation.x, rotation.y, rotation.z, rotation.w)
    self.init(
      SIMD4((1 - 2 * (y * y + z * z)) * scale.x, 2 * (x * y + w * z) * scale.x, 2 * (x * z - w * y) * scale.x, 0),
      SIMD4(2 * (x * y - w * z) * scale.y, (1 - 2 * (x * x + z * z)) * scale.y, 2 * (y * z + w * x) * scale.y, 0),
      SIMD4(2 * (x * z + w * y) * scale.z, 2 * (y * z - w * x) * scale.z, (1 - 2 * (x * x + y * y)) * scale.z, 0),
      SIMD4(position.x, position.y, position.z, 1)
    )
  }

  public init(translation: Vector3) {
    self = matrix_identity_double4x4
    columns.3 = SIMD4(translation.x, translation.y, translation.z, 1)
  }

  public var float: simd_float4x4 {
    simd_float4x4(SIMD4<Float>(columns.0), SIMD4<Float>(columns.1), SIMD4<Float>(columns.2), SIMD4<Float>(columns.3))
  }
}

public typealias Color = SIMD3<Float>

extension SIMD3 where Scalar == Float {
  public init(hex: Int) {
    func toLinear(_ byte: Int) -> Float {
      let value = Double(byte & 255) / 255
      return Float(value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4))
    }
    self.init(toLinear(hex >> 16), toLinear(hex >> 8), toLinear(hex))
  }
}

public struct Sphere: Equatable {
  public var centre: SIMD3<Float>
  public var radius: Float

  public init(centre: SIMD3<Float>, radius: Float) {
    (self.centre, self.radius) = (centre, radius)
  }
}

// JavaScript rounds halves up and gives sign 0 for zero.
func jsRound(_ value: Double) -> Double { floor(value + 0.5) }
func jsSign(_ value: Double) -> Double { value > 0 ? 1 : value < 0 ? -1 : 0 }
