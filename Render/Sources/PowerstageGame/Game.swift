import Foundation
import PowerstageAudio
import PowerstageCore
import PowerstageRender
import simd

public enum GameMode { case loading, title, driving, paused, finished }

private let exposure: Float = 0.68
private let cabinSpeedBlur = 0.45
/// Half the browser's 4096: saves 3 ms a frame on an A12.
private let shadowMapSize = 2048

/// The session of main.ts: one loaded stage, the car, the race, and what the HUD shows of them.
/// `enter`, `press` and `refreshHud` belong to the main thread; `step` may run elsewhere as long as nothing else uses the game.
public final class Game {
  public let hud: Hud
  public private(set) var stage: Stage?
  public private(set) var race: Race?
  public var view = CameraView.chase
  private let renderer: Renderer
  private let aspect: Double
  private let isTest: Bool
  private let settings: Settings
  private let results: Results
  private let audio: GameAudio?
  private let rumble: PadRumble?
  private let rig = CarRig()
  private let ghostCar: GhostCar
  private let cockpit: Cockpit
  private var roads: [Course: Road] = [:]
  private var events: [Race.Event] = []
  private var controls = Controls()

  /// Tests need no controller, skip the countdown and must bring their own results, so that they never beat the player's.
  public init(renderer: Renderer, hud: Hud, aspect: Double, settings: Settings, results: Results, isTest: Bool, hasSoundAndRumble: Bool = false) {
    (self.renderer, self.hud, self.aspect, self.settings, self.results, self.isTest) = (renderer, hud, aspect, settings, results, isTest)
    audio = hasSoundAndRumble ? GameAudio(isMuted: !settings.hasSound) : nil
    rumble = hasSoundAndRumble ? PadRumble() : nil
    // The ghost copies the car, so it comes before the cockpit does.
    ghostCar = GhostCar(rig.car)
    cockpit = Cockpit(rig.car)
  }

  public var arc: Double {
    guard let stage else { return 0 }
    return stage.road.locate(stage.vehicle.state.x, stage.vehicle.state.z).row.arc
  }

  private var isRacing: Bool { hud.mode == .driving || hud.mode == .paused }

  // MARK: Stages

  /// Loads in the background. The old stage goes first, because two do not fit well in the memory of an Apple TV.
  public func enter(_ id: StageId, then done: @escaping (Error?) -> Void = { _ in }) {
    hud.setMode(.loading)
    hud.progress = 0.2
    (stage, race) = (nil, nil)
    renderer.forgetStage()
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let built = Result { try build(id) }
      DispatchQueue.main.async { [self] in
        do {
          open(try built.get())
          done(nil)
        } catch {
          done(error)
        }
      }
    }
  }

  public func build(_ id: StageId) throws -> Stage {
    for candidate in StageId.allCases {
      let course = Course(stage: candidate, length: settings.length)
      if roads[course] == nil { roads[course] = Road(course.road) }
    }
    let built = try Stage(id, roads[Course(stage: id, length: settings.length)]!)
    built.chase.camera.aspect = aspect
    built.sky.sky.sun.shadow.size = shadowMapSize
    built.scene.add(rig.root, ghostCar.root)
    built.vehicle.placeOnRoad(START_Z)
    built.world.fill(START_Z)
    try renderer.prepareStage(built.scene)
    built.chase.update(state: built.vehicle.state, delta: 0.001, origin: built.origin, view: .chase)
    try renderer.warmUp(scene: built.scene, camera: built.chase.camera, film: FilmOptions(delta: 0.001, speed: 0, exposure: exposure))
    built.world.prepareChunk = { [renderer] chunk in
      do {
        for node in chunk.nodes { try renderer.prepare(node) }
      } catch {
        NSLog("GAME chunk %d failed: %@", chunk.index, String(describing: error))
      }
    }
    return built
  }

  public func open(_ built: Stage) {
    stage = built
    showStages()
    hud.setMode(.title)
  }

  private func showStages() {
    guard let stage else { return }
    hud.length = settings.length
    hud.hasGhost = settings.hasGhost
    hud.hasSound = settings.hasSound
    hud.stage = stage.id
    hud.cards = StageId.allCases.map { id in
      let course = Course(stage: id, length: settings.length)
      return StageCard(id: id, name: id.definition.name, kilometres: (roads[course]?.finishArc ?? 0) / 1000, best: results.best(course)?.total)
    }
  }

  // MARK: Actions

  public func start() {
    guard let stage, hud.hasPad || isTest else { return }
    race = Race(Course(stage: stage.id, length: settings.length), stage, results, hasCountdown: !isTest)
    events = []
    hud.setMode(.driving)
    hud.beginRun()
    audio?.start()
    guard let race, race.isWaiting else { return }
    hud.showCount(Int(race.countdown.rounded(.up)))
    audio?.beep(.count)
  }

  /// For tests: moves the car without touching the clock.
  public func place(at z: Double) {
    stage?.vehicle.placeOnRoad(z)
    stage?.world.fill(z)
  }

  private func leave() {
    guard hud.mode == .paused || hud.mode == .finished else { return }
    silence()
    race = nil
    place(at: START_Z)
    showStages()
    hud.setMode(.title)
  }

  public func pause() {
    silence()
    if hud.mode == .driving { hud.setMode(.paused) }
  }

  private func silence() {
    audio?.pause()
    rumble?.stop()
  }

  private func resume() {
    guard hud.mode == .paused else { return }
    audio?.start()
    hud.setMode(.driving)
  }

  public func press(_ action: Action) {
    if hud.mode == .loading { return }
    switch action {
    case .up, .down, .left, .right: move(action)
    case .confirm: confirm()
    case .back: hud.mode == .paused ? resume() : leave()
    case .pause: hud.mode == .paused ? resume() : hud.mode == .finished ? confirm() : pause()
    case .restart: if isRacing { start() }
    case .recover:
      guard hud.mode == .driving, let stage, race?.isWaiting == false else { return }
      stage.vehicle.placeOnRoad(stage.road.locate(stage.vehicle.state.x, stage.vehicle.state.z).row.z)
    case .camera:
      let views = CameraView.allCases.filter { $0 != .orbit }
      view = views[((views.firstIndex(of: view) ?? 0) + 1) % views.count]
    }
  }

  private func move(_ direction: Action) {
    if hud.move(direction) { return }
    guard hud.mode == .title, hud.selection == .start, direction == .left || direction == .right, let stage else { return }
    let stages = StageId.allCases
    let current = stages.firstIndex(of: stage.id)!
    enter(stages[(current + (direction == .left ? -1 : 1) + stages.count) % stages.count], then: report)
  }

  private func confirm() {
    if hud.isTooSoonToConfirm { return }
    switch hud.selection {
    case .stage(let id): id == stage?.id ? start() : enter(id, then: report)
    case .start, .restart: start()
    case .resume: resume()
    case .leave: leave()
    case .length:
      guard let stage else { return }
      settings.length = settings.length == .full ? .half : .full
      enter(stage.id, then: report)
    case .ghost:
      settings.hasGhost.toggle()
      hud.hasGhost = settings.hasGhost
    case .sound:
      settings.hasSound.toggle()
      hud.hasSound = settings.hasSound
      audio?.setMuted(!settings.hasSound)
    case nil: return
    }
  }

  private func report(_ error: Error?) {
    guard let error else { return }
    NSLog("GAME loading failed: %@", String(describing: error))
    hud.failure = String(describing: error)
  }

  // MARK: Frames

  /// Nil controls let the autopilot drive.
  public func step(_ delta: Double, controls wanted: Controls?, lines: Int) {
    guard let stage else { return }
    let vehicle = stage.vehicle
    controls = hud.mode == .finished ? rollToStop(stage.road, vehicle.state) : (hud.mode == .driving ? wanted : nil) ?? driveAlongRoad(stage.road, vehicle.state)
    if let race {
      if let event = race.update(delta, controls) { events.append(event) }
    } else {
      vehicle.update(delta, controls, stage.world.treesNear(vehicle.state.z))
      if arc > stage.road.finishArc { place(at: START_Z) }
    }

    stage.rebase()
    let (state, origin, camera) = (vehicle.state, stage.origin, stage.chase.camera)
    let shownView = shownView
    stage.world.update(state.z, delta: delta)
    rig.update(state, origin: origin, isBraking: controls.brake > 0.1 || controls.handbrake > 0.5)
    stage.tracks.update(state, origin: origin)
    cockpit.setVisible(shownView == .driver)
    if shownView == .driver { cockpit.update(state, delta: delta, handbrake: controls.handbrake) }
    stage.chase.update(state: state, delta: delta, origin: origin, view: shownView)
    placeGhost()

    let pixelScale = Double(lines) / (2 * tan(camera.fov * .pi / 360))
    let halfWidth = stage.road.locate(state.x, state.z).row.halfWidth
    stage.spray.update(state: state, delta: delta, origin: origin, halfWidth: halfWidth, camera: camera.position, pixelScale: pixelScale)
    let gaze = camera.worldDirection
    stage.sky.followShadows(Vector3(state.x - origin.x + gaze.x * 45, state.y - origin.y, state.z - origin.z + gaze.z * 45))
    if let race { playFeedback(delta, race: race, stage: stage, halfWidth: halfWidth) }
  }

  private func playFeedback(_ delta: Double, race: Race, stage: Stage, halfWidth: Double) {
    let state = stage.vehicle.state
    let speed = hypot(state.velocityX, state.velocityZ)
    let slip = state.wheels.reduce(0) { $0 + $1.slip } / 4
    let frame = AudioFrame(
      rpm: state.rpm, gear: state.gear, throttle: controls.throttle, speed: speed, slip: slip, impact: state.impact,
      isAirborne: state.isAirborne, isOffRoad: abs(state.offset) > halfWidth, isPaved: stage.id.definition.isPaved)
    audio?.update(frame, delta: delta)
    if hud.mode != .driving { return }
    rumble?.update(isAirborne: state.isAirborne, impact: state.impact, slide: race.isWaiting ? 0 : slip, delta: delta)
    if !race.isWaiting { audio?.callNote(stage.paceNotes.upcoming(arc), arc: arc, speed: speed) }
  }

  private var shownView: CameraView {
    if hud.mode != .driving { return .orbit }
    return race?.isWaiting == true ? .chase : view
  }

  private func placeGhost() {
    guard let stage else { return }
    let pose = isRacing && settings.hasGhost ? race?.ghostPose : nil
    ghostCar.update(pose, origin: stage.origin, player: rig.root.position, camera: stage.chase.camera.position)
  }

  public func film(delta: Double) -> FilmOptions {
    let speed = abs(stage?.vehicle.state.forwardSpeed ?? 0)
    let blurred = switch shownView {
    case .orbit, .trackside: 0.0
    case .driver: speed * cabinSpeedBlur
    default: speed
    }
    return FilmOptions(delta: Float(delta), speed: Float(blurred), exposure: exposure)
  }

  /// Shows the last step and what happened in it.
  public func refreshHud(delta: Double) {
    hud.pass(delta)
    guard let stage, let race else { return }
    for event in events { show(event, race: race, stage: stage) }
    events.removeAll()
    guard hud.mode == .driving else { return }

    let (state, place) = (stage.vehicle.state, arc)
    let notes = stage.paceNotes.upcoming(place).prefix(3).map { ShownNote(note: $0, metres: $0.start - place) }
    hud.show(state: state, controls: controls, distance: race.distance, time: race.time, gap: settings.hasGhost ? race.gap : nil, notes: Array(notes), halfWidth: stage.road.locate(state.x, state.z).row.halfWidth)
  }

  private func show(_ event: Race.Event, race: Race, stage: Stage) {
    switch event {
    case .count(let left):
      hud.showCount(left)
      audio?.beep(left == 0 ? .go : .count)
    case .split(let kilometre, let seconds, let best): hud.showSplit(kilometre: kilometre, seconds: seconds, best: best)
    case .stranded: hud.showMessage("Press X to get back on the road")
    case .finished(let seconds, let best):
      if isTest { return start() }
      let name = stage.id.definition.name
      hud.finish = Finish(name: race.course.length == .half ? "Half \(name)" : name, seconds: seconds, best: best)
      hud.setMode(.finished)
    }
  }
}
