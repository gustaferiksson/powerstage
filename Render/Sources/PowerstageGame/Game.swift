import Foundation
import PowerstageAudio
import PowerstageCore
import PowerstageRender
import simd

public enum GameMode { case loading, title, driving, paused, finished, replay }

private let exposure: Float = 0.68
private let cabinSpeedBlur = 0.45
private let NOTABLE_JUMP = 15.0
/// Seconds that a test drive goes back for another try at a corner.
private let REWIND = 6.0
/// Half the browser's 4096: saves 3 ms a frame on an A12.
private let shadowMapSize = 2048

/// One car as it is shown: built off the main thread, used on it.
private struct CarModel {
  let id: CarId
  let livery: Int
  let rig: CarRig
  let ghost: GhostCar
  let cockpit: Cockpit

  init(_ id: CarId, livery: Int) {
    (self.id, self.livery) = (id, livery)
    rig = CarRig(id, livery: livery)
    // The ghost copies the car, so it comes before the cockpit does.
    ghost = GhostCar(rig.car)
    cockpit = Cockpit(rig.car)
  }
}

private enum Drive { case free, career, daily, trial }

/// Roads that are made, for use on any thread.
private final class Roads {
  private let lock = NSLock()
  private var made: [Course: Road] = [:]

  subscript(course: Course) -> Road? {
    get { lock.withLock { made[course] } }
    set { lock.withLock { made[course] = newValue } }
  }
}

/// The session of main.ts: one loaded stage, the car, the race, and what the HUD shows of them.
/// `enter`, `press` and `refreshHud` belong to the main thread; `step` may run elsewhere as long as nothing else uses the game.
public final class Game {
  public let hud: Hud
  public private(set) var stage: Stage?
  public private(set) var garage: Garage?
  public private(set) var race: Race?
  public var view = CameraView.chase
  public var shownScene: Scene? { hud.screen == .garage ? garage?.scene : stage?.scene }
  public var shownCamera: PerspectiveCamera? { hud.screen == .garage ? garage?.camera : stage?.chase.camera }
  private let renderer: Renderer
  private let aspect: Double
  private let isTest: Bool
  private let settings: Settings
  private let results: Results
  private let audio: GameAudio?
  private let rumble: PadRumble?
  private let career: Career
  private var model: CarModel
  private var isSwapping = false
  private var wanted: (car: CarId, livery: Int)
  private var afterSwap: [() -> Void] = []
  private var course: Course?
  private var kind = Drive.free
  private let roads = Roads()
  private var drives: [Course: TestDrive] = [:]
  private var longestJump = 0.0
  private var measuring: Set<Build> = []
  private var events: [Race.Event] = []
  private var controls = Controls()
  private var replay = Replay()
  private var replayTime = 0.0
  private var replayView = CameraView.replay
  private var stateBeforeReplay: VehicleState?

  /// Tests need no controller, skip the countdown and must bring their own results, so that they never beat the player's.
  public init(renderer: Renderer, hud: Hud, aspect: Double, settings: Settings, results: Results, car: CarId? = nil, isTest: Bool, hasSoundAndRumble: Bool = false, store: CareerStore? = nil) {
    (self.renderer, self.hud, self.aspect, self.settings, self.results, self.isTest) = (renderer, hud, aspect, settings, results, isTest)
    audio = hasSoundAndRumble ? GameAudio(isMuted: !settings.hasSound) : nil
    rumble = hasSoundAndRumble ? PadRumble() : nil
    career = Career(defaults: settings.defaults, store: store)
    let shown = car ?? settings.car
    wanted = (shown, career.cars.first { $0.setup.car == shown }?.livery ?? 0)
    model = CarModel(wanted.car, livery: wanted.livery)
    hud.career = career
    if let car { settings.car = car }
  }

  public func syncCareer() -> Bool {
    guard hud.mode == .title, hud.screen != .report, career.progress == nil, !isSwapping else { return false }
    if career.sync() {
      if !freeCars.contains(settings.car) { settings.car = career.selected.setup.car }
      if hud.screen == .title { openTitle() } else { openCareer() }
    }
    return true
  }

  public var arc: Double {
    guard let stage else { return 0 }
    return stage.road.locate(stage.vehicle.state.x, stage.vehicle.state.z).row.arc
  }

  private var isRacing: Bool { hud.mode == .driving || hud.mode == .paused }

  // MARK: Stages

  /// Loads in the background. The old stage goes first, because two do not fit well in the memory of an Apple TV.
  public func enter(_ id: StageId, then done: @escaping (Error?) -> Void = { _ in }) { load(Course(stage: id, length: settings.length, isNight: settings.isNight), then: done) }

  private func load(_ course: Course, then done: @escaping (Error?) -> Void) { load(course, selected: hud.selection, then: done) }

  private func load(_ course: Course, selected: MenuItem?, then done: @escaping (Error?) -> Void) {
    leaveGarage()
    hud.setMode(.loading)
    if isSwapping {
      afterSwap.append { [self] in load(course, selected: selected, then: done) }
      return
    }
    hud.progress = 0.2
    (stage, race) = (nil, nil)
    renderer.forgetStage()
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let built = Result { try build(course) }
      DispatchQueue.main.async { [self] in
        do {
          open(try built.get(), selected: selected, course: course)
          done(nil)
        } catch {
          done(error)
        }
      }
    }
  }

  public func build(_ id: StageId) throws -> Stage { try build(Course(stage: id, length: settings.length, isNight: settings.isNight)) }

  public func build(_ course: Course) throws -> Stage {
    for needed in StageId.allCases.map({ Course(stage: $0, length: settings.length) }) + [course.byDay] where roads[needed] == nil {
      roads[needed] = Road(needed.road)
    }
    let built = try Stage(course.stage, roads[course.byDay]!, isNight: course.isNight, car: spec(of: model.id))
    built.chase.camera.aspect = aspect
    (built.chase.eye, built.chase.bonnet) = (model.rig.car.eye, model.rig.car.layout.bonnetCamera)
    built.sky.sky.sun.shadow.size = shadowMapSize
    built.scene.add(model.rig.root, model.ghost.root)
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

  public func open(_ built: Stage, selected: MenuItem? = nil, course: Course? = nil) {
    stage = built
    self.course = course ?? Course(stage: built.id, length: built.road === roads[Course(stage: built.id, length: .half)] ? .half : .full, isNight: built.isNight)
    showStages()
    hud.reopenTitle(at: selected)
  }

  // MARK: Cars

  /// Free play has the cars of the career as they are upgraded, but never damaged.
  private func spec(of car: CarId) -> CarSpec { (career.cars.first { $0.setup.car == car }?.setup ?? CarSetup(car)).spec() }

  private var freeCars: [CarId] { CarId.allCases.filter { career.owns($0) || $0 == .yaris } }

  /// Builds the body in the background and then puts it on the stage. Of quick changes only the last one counts.
  private func show(_ car: CarId, livery: Int? = nil, then done: @escaping () -> Void = {}) {
    wanted = (car, livery ?? career.cars.first { $0.setup.car == car }?.livery ?? 0)
    afterSwap.append(done)
    if isSwapping { return }
    isSwapping = true
    swapCar()
  }

  private func swapCar() {
    let (car, livery) = wanted
    if (car, livery) == (model.id, model.livery) { return finishSwap() }
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let next = CarModel(car, livery: livery)
      let prepared = Result { try renderer.prepare(next.rig.root); try renderer.prepare(next.ghost.root) }
      DispatchQueue.main.async { [self] in
        if case .failure(let error) = prepared { report(error) }
        stage?.scene.remove(model.rig.root, model.ghost.root)
        garage?.scene.remove(model.rig.root)
        model = next
        stage?.scene.add(next.ghost.root)
        if hud.screen == .garage, let garage {
          garage.scene.add(next.rig.root)
          garage.place(next.rig)
          next.cockpit.setVisible(false)
        } else {
          stage?.scene.add(next.rig.root)
        }
        if let chase = stage?.chase { (chase.eye, chase.bonnet) = (next.rig.car.eye, next.rig.car.layout.bonnetCamera) }
        stage?.vehicle.change(to: spec(of: car))
        (car, livery) == wanted ? finishSwap() : swapCar()
      }
    }
  }

  private func finishSwap() {
    isSwapping = false
    let waiting = afterSwap
    afterSwap = []
    for done in waiting { done() }
  }

  private func showStages() {
    guard let stage else { return }
    hud.length = settings.length
    hud.isNight = settings.isNight
    hud.freeCar = settings.car
    hud.hasGhost = settings.hasGhost
    hud.hasSound = settings.hasSound
    hud.stage = stage.id
    hud.cards = StageId.allCases.map { id in
      let course = Course(stage: id, length: settings.length, isNight: settings.isNight)
      let best = results.best(course, settings.car)?.total
      return StageCard(id: id, name: id.definition.name, place: id.definition.place, kilometres: (roads[course.byDay]?.finishArc ?? 0) / 1000, best: best, medal: best.flatMap { medal($0, course, settings.car) })
    }
  }

  // MARK: Actions

  /// Free play, on the stage that is open.
  public func start() {
    guard let stage, hud.hasPad || isTest else { return }
    let car = settings.car
    prepare(Course(stage: stage.id, length: settings.length, isNight: settings.isNight), car) { [self] course in run(course, car: car, spec: spec(of: car), .free) }
  }

  public func openTrial() {
    hud.trial.car = settings.car
    startTrial(stage?.id ?? .snow)
  }

  private func startTrial(_ id: StageId) {
    guard hud.hasPad || isTest else { return }
    let car = hud.trial.car
    prepare(Course(stage: id, length: .half), car) { [self] course in run(course, car: car, spec: trialSpec, .trial) }
  }

  private var trialSpec: CarSpec { HANDLINGS[hud.trial.handling].applied(to: spec(of: hud.trial.car)) }

  private func changeTrial(_ action: Action) {
    guard kind == .trial, hud.mode == .driving, let stage else { return }
    let step = action == .previous || action == .left || action == .up ? -1 : 1
    switch action {
    case .previous, .next:
      hud.trial.handling = (hud.trial.handling + step + HANDLINGS.count) % HANDLINGS.count
      if !isSwapping { stage.vehicle.adjust(to: trialSpec) }
    case .left, .right:
      let cars = CarId.allCases
      hud.trial.car = cars[(cars.firstIndex(of: hud.trial.car)! + step + cars.count) % cars.count]
      show(hud.trial.car) { [self] in
        guard kind == .trial, isRacing else { return }
        self.stage?.vehicle.adjust(to: trialSpec)
        (replay, hud.rpmLimit) = (Replay(), trialSpec.maxRpm)
        audio?.change(to: hud.trial.car, exhaustLevel: exhaustLevel(of: hud.trial.car))
      }
    default:
      let stages = StageId.allCases
      startTrial(stages[(stages.firstIndex(of: stage.id)! + step + stages.count) % stages.count])
    }
  }

  private func exhaustLevel(of car: CarId) -> Int { career.cars.first { $0.setup.car == car }?.setup[.exhaust] ?? 0 }

  private func startDaily() {
    guard hud.hasPad || isTest, let daily = hud.daily, daily.kilometres != nil else { return }
    prepare(daily.course, daily.car) { [self] course in run(course, car: daily.car, spec: CarSetup(daily.car).spec(), .daily) }
  }

  /// The time and trail of the test driver, which the rivals follow.
  private func measure(_ course: Course, then done: @escaping (Road, TestDrive) -> Void) {
    if let road = roads[course.byDay], let drive = drives[course.byDay] { return done(road, drive) }
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let road = roads[course.byDay] ?? Road(course.road)
      let drive = testDrive(course, road)
      DispatchQueue.main.async { [self] in
        // The stage that is open may have made the same road meanwhile, and it must stay the one.
        let kept = roads[course.byDay] ?? road
        (roads[course.byDay], drives[course.byDay]) = (kept, drive)
        done(kept, drive)
      }
    }
  }

  /// The next stage of the rally, or the same one again after a restart.
  private func startCareerStage() {
    guard hud.hasPad || isTest, let course = career.nextCourse else { return }
    hud.setMode(.loading)
    measure(course) { [self] _, _ in
      prepare(course, career.selected.setup.car) { [self] _ in
        guard let start = career.beginStage() else { return }
        run(start.course, car: start.car, spec: start.spec, .career, penalty: start.penalty)
      }
    }
  }

  private func prepare(_ course: Course, _ car: CarId, then begin: @escaping (Course) -> Void) {
    hud.setMode(.loading)
    show(car) { [self] in
      if stage != nil && self.course == course { return begin(course) }
      load(course) { [self] error in
        if let error { return report(error) }
        begin(course)
      }
    }
  }

  private func run(_ course: Course, car: CarId, spec: CarSpec, _ kind: Drive, penalty: Double = 0) {
    leaveGarage()
    guard let stage else { return }
    stage.vehicle.change(to: spec)
    self.kind = kind
    (hud.isCareerStage, hud.isDailyStage, hud.isTrial, hud.rpmLimit) = (kind == .career, kind == .daily, kind == .trial, spec.maxRpm)
    race = Race(course, stage, kind == .career || kind == .trial ? nil : results, car: car, chase: chase(course, car, kind, penalty), hasCountdown: !isTest && kind != .trial)
    hud.gapName = race?.chase?.name ?? "Ghost"
    longestJump = career.record[.jump]
    events = []
    replay = Replay()
    hud.setMode(.driving)
    hud.beginRun()
    audio?.change(to: car, exhaustLevel: exhaustLevel(of: car))
    audio?.start()
    if !hud.hasPad && !isTest { return pause() }
    guard let race, race.isWaiting else { return }
    hud.showCount(Int(race.countdown.rounded(.up)))
    audio?.beep(.count)
  }

  private func chase(_ course: Course, _ car: CarId, _ kind: Drive, _ penalty: Double) -> Chase? {
    guard kind == .career || kind == .daily, let drive = drives[course.byDay], let road = roads[course.byDay] else { return nil }
    if kind == .daily { return Chase(drive, road, name: "Gold", target: expectedSeconds(course, car, drive: drive.seconds) * Medal.gold.share) }
    let (times, target) = (career.rivalTimes, career.target)
    return Chase(drive, road, name: String(RIVALS[target].name.split(separator: " ").last!), target: times[target], rivals: times, penalty: penalty)
  }

  /// For tests: moves the car without touching the clock.
  public func place(at z: Double) {
    stage?.vehicle.placeOnRoad(z)
    stage?.world.fill(z)
    race?.skip(to: z)
  }

  private func leave() {
    guard hud.mode == .paused || hud.mode == .finished else { return }
    if kind == .career { abandon() }
    silence()
    race = nil
    place(at: START_Z)
    switch kind {
    case .free, .trial: openTitle()
    case .career: openCareer()
    case .daily: openDaily()
    }
  }

  /// The damage stays when a stage is left or restarted before the finish.
  private func abandon() {
    if let race, !race.isFinished { career.abandonStage(damage: race.damage) }
  }

  private func restart() {
    guard hud.hasPad || isTest else { return }
    switch kind {
    case .free: start()
    case .daily: startDaily()
    case .trial: startTrial(stage?.id ?? .snow)
    case .career:
      abandon()
      startCareerStage()
    }
  }

  public func openDaily() {
    leaveGarage()
    let day = dayNumber()
    if hud.daily?.day != day { hud.daily = DailyCard(day: day, course: .daily(day), car: .daily(day)) }
    hud.open(.daily)
    guard let daily = hud.daily else { return }
    show(daily.car)
    measure(daily.course) { [self] road, drive in
      let good = expectedSeconds(daily.course, daily.car, drive: drive.seconds)
      hud.daily?.kilometres = (road.finishArc - START_Z) / 1000
      hud.daily?.times = Dictionary(uniqueKeysWithValues: [Medal.gold, .silver, .bronze].map { ($0, good * $0.share) })
    }
  }

  public func openDriver() {
    leaveGarage()
    hud.open(.driver)
  }

  public func openReset() { hud.open(.reset) }

  private func resetAll() {
    career.reset()
    results.reset()
    (settings.length, settings.isNight, settings.car, settings.hasGhost, settings.hasSound) = (.full, false, .yaris, true, true)
    audio?.setMuted(false)
    view = .chase
    openTitle()
    enter(.snow, then: report)
  }

  private func openTitle() {
    leaveGarage()
    showStages()
    hud.open(.title)
    show(settings.car)
  }

  public func openCareer() {
    leaveGarage()
    hud.open(.career)
    show(career.selected.setup.car)
  }

  public func openGarage() {
    let room = garage ?? {
      let built = createGarage()
      built.camera.aspect = aspect
      try? renderer.prepareStage(built.scene)
      garage = built
      return built
    }()
    stage?.scene.remove(model.rig.root)
    if !room.scene.children.contains(where: { $0 === model.rig.root }) { room.scene.add(model.rig.root) }
    room.place(model.rig)
    model.cockpit.setVisible(false)
    hud.open(.garage)
  }

  private func leaveGarage() {
    guard let garage else { return }
    garage.scene.remove(model.rig.root)
    model.rig.unpark()
    if let stage, !stage.scene.children.contains(where: { $0 === model.rig.root }) { stage.scene.add(model.rig.root) }
  }

  private func goBack() {
    switch (hud.mode, hud.screen) {
    case (.driving, _): if kind == .trial, let state = replay.rewind(REWIND) { race?.restore(state) }
    case (.paused, _): resume()
    case (.finished, _): leave()
    case (.replay, _): endReplay()
    case (.title, .garage): if hud.closePart() { show(career.selected.setup.car) } else { openCareer() }
    case (.title, .report), (.title, .deals), (.title, .seasons): openCareer()
    case (.title, .career), (.title, .daily), (.title, .driver), (.title, .reset): openTitle()
    default: return
    }
  }

  private func startReplay() {
    guard let stage, replay.seconds > 0 else { return }
    (stateBeforeReplay, replayTime, replayView) = (stage.vehicle.state, 0, .replay)
    stage.world.fill(START_Z)
    hud.setMode(.replay)
  }

  private func endReplay() {
    guard let stage, let state = stateBeforeReplay else { return }
    stage.vehicle.show(state)
    stage.world.fill(stage.road.stationNear(state.x, state.z))
    stateBeforeReplay = nil
    hud.endReplay()
  }

  public func pause() {
    if hud.mode == .replay { return endReplay() }
    silence()
    if hud.mode != .driving { return }
    if kind == .career, let race, !race.isFinished { career.keepDamage(race.damage) }
    hud.setMode(.paused)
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
    case .previous, .next: changeTrial(action)
    case .up, .down, .left, .right: hud.mode == .driving ? changeTrial(action) : move(action)
    case .confirm: confirm()
    case .back: goBack()
    case .pause: hud.mode == .paused ? resume() : hud.mode == .finished ? confirm() : pause()
    // A restart costs time in a career, so there it takes the pause menu.
    case .restart: if isRacing { kind == .career ? pause() : restart() }
    case .recover:
      guard hud.mode == .driving, let race, !race.isWaiting else { return }
      race.recover()
    case .camera where hud.mode == .replay:
      let views = [CameraView.replay, .chase, .bonnet, .driver]
      replayView = views[((views.firstIndex(of: replayView) ?? 0) + 1) % views.count]
    case .camera:
      guard hud.mode == .driving else { return }
      let views = CameraView.allCases.filter { $0 != .orbit && $0 != .replay }
      view = views[((views.firstIndex(of: view) ?? 0) + 1) % views.count]
    }
  }

  private func move(_ direction: Action) {
    if hud.move(direction) {
      if hud.screen == .garage {
        switch hud.selection {
        case .car(let car): show(car)
        case .livery(let livery): show(career.selected.setup.car, livery: livery)
        default: show(career.selected.setup.car)
        }
      }
      return
    }
    guard hud.isAtTop, hud.selection == .start, direction == .left || direction == .right, let stage else { return }
    let stages = StageId.allCases
    let current = stages.firstIndex(of: stage.id)!
    enter(stages[(current + (direction == .left ? -1 : 1) + stages.count) % stages.count], then: report)
  }

  private func confirm() {
    if hud.isTooSoonToConfirm { return }
    guard let item = hud.selection else { return }
    switch item {
    case .stage(let id): id == stage?.id ? start() : enter(id, then: report)
    case .start: start()
    case .restart: restart()
    case .resume: resume()
    case .replay: startReplay()
    case .leave: leave()
    case .length:
      guard let stage else { return }
      settings.length = settings.length == .full ? .half : .full
      enter(stage.id, then: report)
    case .night:
      guard let stage else { return }
      settings.isNight.toggle()
      enter(stage.id, then: report)
    case .freeCar:
      let cars = freeCars
      settings.car = cars[((cars.firstIndex(of: settings.car) ?? 0) + 1) % cars.count]
      showStages()
      show(settings.car)
    case .career, .carryOn: leaveReport()
    case .garage: openGarage()
    case .title: openTitle()
    case .reset: openReset()
    case .resetAll: resetAll()
    case .trial: openTrial()
    case .daily: openDaily()
    case .driveDaily: startDaily()
    case .driver: openDriver()
    case .deal(let index):
      career.enterRally(career.offers[index])
      startCareerStage()
    case .livery(let livery): career.paint(livery)
    case .rally: driveRally()
    case .retire: if hud.confirmsTwice(item) { hud.showRetirement(career.retireRally()) }
    case .seasons: openSeasons()
    case .again(let rally, let season):
      if career.enterAgain(rally, in: season) { startCareerStage() } else if season == career.season.number, rally == career.rallyIndex { driveRally() }
    case .season(let number):
      career.startSeason(number)
      openCareer()
    case .car(let car): pick(car)
    case .component(let component): hud.open(component, at: career.selected.setup[component])
    case .level(let component, let level): choose(component, level)
    case .repair(let part): career.repair(part)
    case .ghost:
      settings.hasGhost.toggle()
      hud.hasGhost = settings.hasGhost
    case .sound:
      settings.hasSound.toggle()
      hud.hasSound = settings.hasSound
      audio?.setMuted(!settings.hasSound)
    }
  }

  private func leaveReport() { hud.mode == .finished ? leave() : openCareer() }

  private func driveRally() {
    if career.progress != nil { return startCareerStage() }
    if !career.canEnter { return openGarage() }
    openDeals()
  }

  public func openDeals() { hud.open(.deals) }
  public func openSeasons() { hud.open(.seasons) }

  private func choose(_ component: Component, _ level: Int) {
    let bought = career.boughtLevel(of: component)
    if level == bought + 1 { career.upgrade(component) } else { career.fit(component, level: level) }
    stage?.vehicle.change(to: spec(of: model.id))
  }

  private func pick(_ car: CarId) {
    if career.selected.setup.car == car {
      hud.openLiveries()
    } else if career.owns(car) {
      career.select(car)
    } else if career.money >= car.price, hud.confirmsTwice(.car(car)) {
      career.buy(car)
    }
  }

  private func report(_ error: Error?) {
    guard let error else { return }
    NSLog("GAME loading failed: %@", String(describing: error))
    hud.failure = String(describing: error)
  }

  // MARK: Frames

  /// Nil controls let the autopilot drive.
  public func step(_ elapsed: Double, controls wanted: Controls?, lines: Int) {
    if hud.screen == .garage, let garage {
      garage.update(delta: elapsed)
      return
    }
    guard let stage else { return }
    let delta = hud.mode == .replay ? elapsed * replay.pace(at: replayTime) : elapsed
    let vehicle = stage.vehicle
    controls = hud.mode == .finished ? rollToStop(stage.road, vehicle.state) : (hud.mode == .driving ? wanted : nil) ?? driveAlongRoad(stage.road, vehicle.state, pace: DriverPace(vehicle.spec, on: stage.id.definition))
    if hud.mode == .replay {
      replayTime += delta
      guard let moment = replay.moment(at: replayTime) else { return }
      vehicle.show(moment.state)
      controls = moment.controls
    } else if let race {
      if let event = race.update(delta, controls) { events.append(event) }
      if !race.isWaiting && replay.seconds < race.time + 2 { replay.record(delta, vehicle.state, controls) }
    } else {
      vehicle.update(delta, controls, stage.world.treesNear(stage.road.stationNear(vehicle.state.x, vehicle.state.z)))
      if arc > stage.road.finishArc { place(at: START_Z) }
    }

    stage.rebase()
    let (state, origin, camera) = (vehicle.state, stage.origin, stage.chase.camera)
    let shownView = shownView
    stage.world.update(stage.road.stationNear(state.x, state.z), delta: delta)
    model.rig.update(state, origin: origin, isBraking: controls.brake > 0.1 || controls.handbrake > 0.5)
    if stage.isNight { stage.sky.sky.lights = model.rig.lights }
    stage.tracks.update(state, origin: origin)
    model.cockpit.setVisible(shownView == .driver)
    if shownView == .driver { model.cockpit.update(state, delta: delta, handbrake: controls.handbrake) }
    stage.chase.update(state: state, delta: delta, origin: origin, view: shownView)
    if race == nil && hud.screen != .title {
      stage.chase.camera.viewShift.x = -0.27
      stage.chase.camera.update()
    }
    placeGhost()

    let pixelScale = Double(lines) / (2 * tan(camera.fov * .pi / 360))
    let halfWidth = stage.road.locate(state.x, state.z).row.halfWidth
    for points in stage.spray.objects { points.material.toCabin = model.rig.toCabin }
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
    if hud.mode == .replay { return replayView }
    if hud.mode != .driving { return .orbit }
    return race?.isWaiting == true ? .chase : view
  }

  private func placeGhost() {
    guard let stage else { return }
    let pose = isRacing && settings.hasGhost ? race?.ghostPose : nil
    model.ghost.update(pose, origin: stage.origin, player: model.rig.root.position, camera: stage.chase.camera.position)
  }

  public func film(delta: Double) -> FilmOptions {
    let speed = abs(stage?.vehicle.state.forwardSpeed ?? 0)
    let blurred = switch shownView {
    case .orbit, .trackside, .replay: 0.0
    case .driver: speed * cabinSpeedBlur
    default: speed
    }
    return FilmOptions(delta: Float(delta), speed: Float(blurred), exposure: exposure)
  }

  /// Test drives the cars that the garage compares, in the background.
  private func measureCars() {
    guard let builds = hud.builds else { return }
    for build in Set([builds.now, builds.next]) where hud.figures[build] == nil && !measuring.contains(build) {
      measuring.insert(build)
      DispatchQueue.global(qos: .userInitiated).async { [self] in
        let figures = CarFigures(build.spec)
        DispatchQueue.main.async { [self] in
          hud.figures[build] = figures
          measuring.remove(build)
        }
      }
    }
  }

  /// Shows the last step and what happened in it.
  public func refreshHud(delta: Double) {
    hud.pass(delta)
    measureCars()
    guard let stage, let race else { return }
    for event in events { show(event, race: race, stage: stage) }
    events.removeAll()
    if hud.mode == .replay {
      hud.showReplay(seconds: min(replayTime, race.time))
      if replayTime >= replay.seconds { endReplay() }
    }
    guard hud.mode == .driving else { return }

    let (state, place) = (stage.vehicle.state, arc)
    let notes = stage.paceNotes.upcoming(place).prefix(3).map { ShownNote(note: $0, metres: $0.start - place) }
    hud.show(state: state, controls: controls, distance: race.distance, time: race.time, gap: settings.hasGhost || race.chase != nil ? race.gap : nil, place: race.chase?.place, notes: Array(notes), halfWidth: stage.road.locate(state.x, state.z).row.halfWidth)
  }

  private func show(_ event: Race.Event, race: Race, stage: Stage) {
    switch event {
    case .count(let left):
      hud.showCount(left)
      audio?.beep(left == 0 ? .go : .count)
    case .split(let kilometre, let seconds, let best): hud.showSplit(kilometre: kilometre, seconds: seconds, best: best)
    case .launched(let strength): hud.showMessage(strength == 1 ? "Perfect launch" : strength > 0.5 ? "Good launch" : "Late launch")
    case .landed(let metres):
      if metres < NOTABLE_JUMP || metres <= longestJump { return }
      longestJump = metres
      hud.showMessage("Your longest jump, \(Int(metres)) m")
    case .shortcut: hud.showMessage("No short cuts")
    case .stranded: hud.showMessage("Press X to get back on the road")
    case .finished(let seconds, let best):
      if kind == .career {
        if let report = career.finishStage(seconds: seconds, damage: race.damage, race.figures) { hud.showReport(report) }
        return
      }
      if kind == .trial { return startTrial(stage.id) }
      if isTest { return start() }
      let medal = medal(seconds, race.course, race.car, drive: kind == .daily ? drives[race.course.byDay]?.seconds : nil)
      if kind == .daily, let day = hud.daily?.day {
        let report = career.finishDaily(day, seconds: seconds, medal: medal, race.figures, race.course, race.car, damage: race.damage)
        hud.finish = Finish(name: "Stage of the day", seconds: seconds, best: best, medal: medal, daily: report, news: report.news)
      } else {
        let news = career.note(race.figures, race.course, race.car, damage: race.damage, medal: medal)
        hud.finish = Finish(name: race.course.title, seconds: seconds, best: best, medal: medal, news: news)
      }
      hud.setMode(.finished)
    }
  }
}
