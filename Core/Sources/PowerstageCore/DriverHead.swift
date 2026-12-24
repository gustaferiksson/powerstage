import Foundation

private let LOOK_DOWN = 0.085
private let NECK_SPEED = 9.0
private let TELEPORT = 6.0
private let MAX_GAZE = 0.36

struct DriverHead {
  private var lean = Vector3()
  private var leanRate = Vector3()
  private var before = Vector3()
  private var gaze = (yaw: 0.0, pitch: 0.0, roll: 0.0)

  mutating func update(state: VehicleState, delta: Double, drift: Double, position: Vector3) -> (eye: Vector3, target: Vector3, up: Vector3) {
    let velocity = Vector3(state.velocityX, state.velocityY, state.velocityZ)
    var change = velocity - before
    before = velocity
    if change.length > TELEPORT {
      (change, lean, leanRate) = (.zero, .zero, .zero)
      gaze = (0, state.pitch, state.roll)
    }

    let force = (change * (1 / delta)).rotated(around: Vector3(0, 1, 0), by: -state.yaw)
    let wanted = Vector3(0.03 * tanh(-force.x / 10), 0.03 * tanh(-force.y / 20), 0.04 * tanh(-force.z / 10))
    leanRate += (wanted - lean) * (NECK_SPEED * NECK_SPEED * delta)
    leanRate -= leanRate * min(1, 2 * NECK_SPEED * delta)
    lean += leanRate * delta

    let settle = 1 - exp(-delta * 3)
    let cornering = state.yawRate * 0.13 * max(0, 1 - abs(drift) / 0.15)
    let glance = MAX_GAZE * tanh((drift * 0.5 + cornering) / MAX_GAZE)
    gaze.yaw += (glance - gaze.yaw) * (1 - exp(-delta * 4))
    gaze.pitch += (state.pitch - gaze.pitch) * settle
    gaze.roll += (state.roll - gaze.roll) * settle
    let lift = (state.pitch - gaze.pitch) * 0.35 - LOOK_DOWN
    let level = (state.roll - gaze.roll) * 0.35

    let body = Euler(x: state.pitch, y: state.yaw, z: state.roll, order: .yxz)
    let turn = Matrix4(position: .zero, rotation: body.quaternion, scale: .one)
    let eye = (DRIVER_EYE + CHASSIS_OFFSET + lean).applying(turn) + position
    let target = Vector3(sin(gaze.yaw) * cos(lift), sin(lift), cos(gaze.yaw) * cos(lift)).applying(turn) + eye
    return (eye, target, Vector3(sin(level), cos(level), 0).applying(turn))
  }
}
