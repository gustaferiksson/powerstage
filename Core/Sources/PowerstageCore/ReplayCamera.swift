import Foundation

private let SHOT_LENGTH = 130.0

private enum Shot { case tall, low, drone, wheel, bend }
private let SHOTS: [Shot] = [.tall, .low, .drone, .bend, .wheel, .tall, .drone, .low]

/// Films a replay like television does. The shot follows from the place on the road, so a replay always looks the same.
struct ReplayCamera {
  private var index = Int.min
  private var shot = Shot.drone
  private var side = 1.0
  private var heading = 0.0

  mutating func update(_ camera: PerspectiveCamera, _ road: Road, state: VehicleState, delta: Double, origin: Vector3) {
    let arc = road.locate(state.x, state.z).row.arc
    let car = Vector3(state.x, state.y, state.z) - origin
    if index != Int(floor(arc / SHOT_LENGTH)) {
      (index, heading) = (Int(floor(arc / SHOT_LENGTH)), state.yaw)
      chooseShot(road)
    }
    heading += atan2(sin(state.yaw - heading), cos(state.yaw - heading)) * (1 - exp(-delta * 1.6))
    camera.up = Vector3(0, 1, 0)

    switch shot {
    case .tall, .low, .bend:
      let place = post(road, side)
      let height = shot == .low ? 0.7 : shot == .tall ? 3.4 : 1.9
      camera.position = Vector3(place.x, road.heightAt(place.x, place.z) + height, place.z) - origin
      camera.lookAt(car.x, car.y + 0.6, car.z)
      let range = camera.position.distance(to: car)
      camera.fov = max(7, min(62, 2 * atan((shot == .low ? 2.6 : 3.4) / range) * 180 / .pi))

    case .drone:
      let across = side * 3.5
      let (forwardX, forwardZ) = (sin(heading), cos(heading))
      camera.position = Vector3(car.x - forwardX * 13 + forwardZ * across, car.y + 7.5, car.z - forwardZ * 13 - forwardX * across)
      camera.lookAt(car.x + forwardX * 5, car.y, car.z + forwardZ * 5)
      camera.fov = 48

    case .wheel:
      let (forwardX, forwardZ) = (sin(state.yaw), cos(state.yaw))
      camera.position = Vector3(car.x - forwardX * 2.3 + forwardZ * side * 1.75, car.y + 0.75 + state.pitch * 2.3, car.z - forwardZ * 2.3 - forwardX * side * 1.75)
      camera.lookAt(car.x + forwardX * 6 + forwardZ * side * 0.9, car.y + 0.55 - state.pitch * 6, car.z + forwardZ * 6 - forwardX * side * 0.9)
      camera.fov = 60
    }

    let ground = road.heightAt(camera.position.x + origin.x, camera.position.z + origin.z) - origin.y
    camera.position.y = max(camera.position.y, ground + 0.45)
  }

  private func post(_ road: Road, _ side: Double) -> (row: RoadRow, x: Double, z: Double) {
    let arc = (Double(index) + (shot == .low ? 0.6 : 0.72)) * SHOT_LENGTH
    return road.place(arc, side * (road.at(road.zAtArc(arc)).halfWidth + (shot == .low ? 1.6 : 2.4)))
  }

  /// Trees stand off the road, so a camera beside it needs a line of sight that stays near the road.
  private mutating func chooseShot(_ road: Road) {
    shot = SHOTS[((index % SHOTS.count) + SHOTS.count) % SHOTS.count]
    side = index % 2 == 0 ? 1 : -1
    if shot == .drone || shot == .wheel { return }
    let hidden = [side, -side].map { side in
      let post = post(road, side)
      let lens = road.heightAt(post.x, post.z) + (shot == .low ? 0.7 : 1.9)
      return [0.05, 0.25, 0.45, 0.98].map { share in
        let car = road.place((Double(index) + share) * SHOT_LENGTH, 0)
        return [0.2, 0.4, 0.6, 0.8].map { part in
          let (x, z) = (post.x + (car.x - post.x) * part, post.z + (car.z - post.z) * part)
          let spot = road.locate(x, z)
          let sight = lens + (road.heightAt(car.x, car.z) + 1 - lens) * part
          return max(0, abs(spot.offset) - spot.row.halfWidth - 3, (road.heightAt(x, z) - sight) * 4)
        }.max()!
      }.max()!
    }
    if hidden[1] < hidden[0] { side = -side }
    if hidden.min()! > 1.5 { shot = .drone }
  }
}
