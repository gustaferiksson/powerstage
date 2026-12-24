import Foundation

public func driveAlongRoad(_ road: Road, _ state: VehicleState) -> Controls {
  let speed = max(0, state.forwardSpeed)
  let row = road.locate(state.x, state.z).row
  let target = road.place(row.arc + 5.5 + speed * 0.38, 0)
  let bearing = atan2(target.x - state.x, target.z - state.z)
  let error = atan2(sin(bearing - state.yaw), cos(bearing - state.yaw))

  var safeSpeed = 42.0
  for distance in stride(from: 0.0, to: 130, by: 5) {
    @inline(__always) func ahead(_ offset: Double) -> RoadRow { road.at(road.zAtArc(row.arc + distance + offset)) }
    let here = ahead(0)
    let curvature = abs(here.curvature)
    let brow = max(0, 2 * here.elevation - ahead(-5).elevation - ahead(5).elevation) / 25
    let turning = min(1, max(curvature, abs(ahead(20).curvature), abs(ahead(35).curvature)) / 0.01)
    let cornerSpeed = (6 / max(curvature + 8 / GRAVITY * brow * turning, 0.001)).squareRoot()
    safeSpeed = min(safeSpeed, (cornerSpeed * cornerSpeed + 2 * 5 * max(0, distance - 6)).squareRoot())
  }

  return Controls(
    throttle: max(0, min(1, (safeSpeed - speed) * 0.4)),
    brake: max(0, min(1, (speed - safeSpeed - 0.8) * 0.25)),
    steer: state.isAirborne ? 0 : max(-1, min(1, error * 2.6 - state.yawRate * 0.12)),
    handbrake: 0
  )
}

public func rollToStop(_ road: Road, _ state: VehicleState) -> Controls {
  let isRolling = state.forwardSpeed > 2
  return Controls(brake: isRolling ? 0.6 : 0, steer: driveAlongRoad(road, state).steer, handbrake: isRolling ? 0 : 1)
}
