import Foundation
import simd

public func viewFrom(eye: Vector3, target: Vector3, up: Vector3) -> Matrix4 {
  let back = (eye - target).normalized
  let right = up.cross(back).normalized
  let above = back.cross(right)
  return Matrix4(
    SIMD4(right.x, above.x, back.x, 0), SIMD4(right.y, above.y, back.y, 0), SIMD4(right.z, above.z, back.z, 0),
    SIMD4(-right.dot(eye), -above.dot(eye), -back.dot(eye), 1)
  )
}

public final class PerspectiveCamera {
  public var position = Vector3()
  public var up = Vector3(0, 1, 0)
  public let near: Double
  public let far: Double
  public var fov = 55.0
  public var aspect = 1.0
  public var viewShift = SIMD2<Double>(0, 0)
  public private(set) var view = matrix_identity_float4x4
  // WebGL clip space, depth -1 to 1.
  public private(set) var projection = matrix_identity_float4x4
  private var target = Vector3()

  public init(near: Double, far: Double) {
    self.near = near
    self.far = far
  }

  public func lookAt(_ x: Double, _ y: Double, _ z: Double) { target = Vector3(x, y, z) }
  public var worldDirection: Vector3 { (target - position).normalized }

  public func update() {
    view = viewFrom(eye: position, target: target, up: up).float
    let scale = 1 / tan(fov * .pi / 360)
    projection = Matrix4(
      SIMD4(scale / aspect, 0, 0, 0), SIMD4(0, scale, 0, 0),
      SIMD4(viewShift.x * 2, -viewShift.y * 2, (far + near) / (near - far), -1),
      SIMD4(0, 0, 2 * far * near / (near - far), 0)
    ).float
  }
}
