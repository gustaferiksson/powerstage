import Foundation

public enum CameraView: CaseIterable { case chase, far, bonnet, driver, trackside, orbit, replay }

/// The angle of view of every camera, standing still and what the speed adds to it.
struct SpeedFeel {
  let chase, bonnet, driver: (still: Double, added: Double)
  let height: Double
  let rattle: Double

  static let calm = SpeedFeel(chase: (52, 8), bonnet: (57, 5), driver: (53, 2), height: 2.1, rattle: 0.004)
  static let browser = SpeedFeel(chase: (52, 20), bonnet: (62, 14), driver: (56, 5), height: 1.95, rattle: 0.007)
}

public final class ChaseCamera {
  public let camera: PerspectiveCamera
  /// The driver's eye and the bonnet camera [height, distance ahead] of the car in use, measured from the road.
  public var eye = Vector3(DRIVER_X, 1.165, -0.09)
  public var bonnet = SIMD2(1.2, 0.98)
  var feel = SpeedFeel.calm
  private let road: Road
  private var head = DriverHead()
  private var director = ReplayCamera()
  private var trackside = Vector3()
  private var tracksideArc = -Double.infinity
  private var heading = 0.0
  private var elevation = 0.0
  private var shake = 0.0
  private var clock = 0.0
  private var isFirst = true

  public init(_ road: Road) {
    self.road = road
    camera = PerspectiveCamera(near: 0.12, far: road.ground == nil ? 6000 : 14000)
  }

  private func keepAboveGround(_ clearance: Double, _ origin: Vector3) {
    let ground = road.heightAt(camera.position.x + origin.x, camera.position.z + origin.z) - origin.y
    camera.position.y = max(camera.position.y, ground + clearance)
  }

  public func update(state: VehicleState, delta: Double, origin: Vector3, view: CameraView) {
    clock += delta
    let speed = hypot(state.velocityX, state.velocityZ)
    let travel = speed > 4 && state.forwardSpeed > 0 ? atan2(state.velocityX, state.velocityZ) : state.yaw
    let drift = atan2(sin(travel - state.yaw), cos(travel - state.yaw))
    let wanted = state.yaw + drift * 0.55
    let turn = atan2(sin(wanted - heading), cos(wanted - heading))
    heading += isFirst ? turn : turn * (1 - exp(-delta * 7))
    elevation += isFirst ? state.y - elevation : (state.y - elevation) * (1 - exp(-delta * 13))
    shake = max(shake * exp(-delta * 6), min(1, state.impact / 12))
    isFirst = false

    let car = Vector3(state.x, state.y, state.z) - origin
    let rattle = min(1, speed / 45) * feel.rattle + shake * 0.14
    let jitterX = sin(clock * 47) * rattle
    let jitterY = sin(clock * 61 + 1) * rattle

    camera.fov = feel.chase.still + min(1, speed / 50) * feel.chase.added
    camera.up = Vector3(0, 1, 0)

    switch view {
    case .chase, .far:
      let (distance, height, aim) = view == .chase ? (6.0, feel.height, 0.95) : (8.2, 2.9, 1.0)
      let reach = distance - min(0.5, speed * 0.012)
      camera.position = Vector3(car.x - sin(heading) * reach, elevation - origin.y + height, car.z - cos(heading) * reach)
      keepAboveGround(0.5, origin)
      camera.position.x += jitterX
      camera.position.y += jitterY
      camera.lookAt(car.x + sin(heading) * 3, elevation - origin.y + aim, car.z + cos(heading) * 3)

    case .bonnet:
      let (sine, cosine) = (sin(state.yaw), cos(state.yaw))
      let forward = bonnet.y
      camera.up = Vector3(-state.roll * cosine, 1, state.roll * sine)
      camera.position = Vector3(car.x + sine * forward + jitterX, car.y + bonnet.x - state.pitch * forward + jitterY, car.z + cosine * forward)
      camera.lookAt(car.x + sine * 12, car.y + bonnet.x - 0.25 - state.pitch * 12, car.z + cosine * 12)
      camera.fov = feel.bonnet.still + min(1, speed / 50) * feel.bonnet.added

    case .driver:
      let gaze = head.update(state: state, delta: delta, drift: drift, seat: eye, position: car)
      camera.up = gaze.up
      camera.position = gaze.eye
      camera.lookAt(gaze.target.x, gaze.target.y, gaze.target.z)
      camera.fov = feel.driver.still + min(1, speed / 50) * feel.driver.added

    case .trackside:
      let arc = road.locate(state.x, state.z).row.arc
      let gap = tracksideArc - arc
      if gap < -30 || gap > 90 {
        tracksideArc = arc + 48
        let side = Int(floor(arc / 48)) % 2 == 0 ? 1.0 : -1.0
        let place = road.place(tracksideArc, side * (road.at(road.zAtArc(tracksideArc)).halfWidth + 2.6))
        trackside = Vector3(place.x, road.heightAt(place.x, place.z) + 3.6, place.z)
      }
      camera.position = trackside - origin
      camera.lookAt(car.x, car.y + 0.6, car.z)
      let range = hypot(camera.position.x - car.x, camera.position.z - car.z)
      camera.fov = max(9, min(55, 2 * atan(4.2 / range) * 180 / .pi))

    case .orbit:
      let angle = heading + .pi * 0.8 + clock * 0.16
      let height = 1.05 + sin(clock * 0.21) * 0.45
      camera.position = Vector3(car.x + sin(angle) * 7, car.y + height, car.z + cos(angle) * 7)
      keepAboveGround(0.55, origin)
      camera.lookAt(car.x, car.y + 0.62, car.z)
      camera.fov = 42

    case .replay:
      director.update(camera, road, state: state, delta: delta, origin: origin)
    }

    camera.viewShift = view == .orbit ? SIMD2(camera.aspect > 1.2 ? -0.17 : 0, 0.1) : SIMD2(0, 0)
    camera.update()
  }
}
