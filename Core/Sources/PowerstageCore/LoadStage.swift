import Foundation

private let REBASE_DISTANCE = 800.0

public final class Stage {
  public let id: StageId
  public let isNight: Bool
  public let road: Road
  public let scene = Scene()
  public let sky: SkySetup
  public let world: World
  public let vehicle: Vehicle
  public let spray: Spray
  public let tracks: TyreTracks
  public let chase: ChaseCamera
  public let paceNotes: PaceNotes
  public private(set) var origin = Vector3()

  public init(_ id: StageId, _ road: Road, isNight: Bool = false, car spec: CarSpec = CarSpec()) throws {
    let definition = id.definition
    self.id = id
    self.isNight = isNight
    self.road = road
    sky = try SkySetup(isNight ? id.nightSky : definition.sky)
    world = try World(road, id)
    vehicle = Vehicle(road: road, stage: definition, spec: spec)
    spray = Spray(sunDirection: sky.sky.sun.direction, look: definition.spray)
    tracks = TyreTracks(road, definition.tracks)
    chase = ChaseCamera(road)
    paceNotes = PaceNotes(road)
    scene.sky = sky.sky
    scene.add(world.root)
    scene.add(spray.objects)
    scene.add(tracks.objects)
  }

  public func rebase() {
    let state = vehicle.state
    if hypot(state.x - origin.x, state.z - origin.z) < REBASE_DISTANCE { return }
    let next = Vector3(jsRound(state.x), jsRound(state.y), jsRound(state.z))
    let shift = origin - next
    spray.shift(shift)
    tracks.shift(shift)
    origin = next
    world.root.position = -origin
  }
}
