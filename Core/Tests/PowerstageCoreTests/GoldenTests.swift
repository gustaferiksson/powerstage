import XCTest
import simd
@testable import PowerstageCore

private typealias Json = [String: Any]

private let golden: Json = {
  let url = Bundle.module.resourceURL!.appendingPathComponent("Golden/golden.json")
  return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! Json
}()

private func numbers(_ value: Any?) -> [Double] { (value as! [Any]).map { ($0 as? NSNumber)?.doubleValue ?? .nan } }
private func table(_ value: Any?) -> [[Double]] { (value as! [Any]).map { numbers($0) } }
private func stage(_ id: StageId) -> Json { (golden["stages"] as! Json)[id.rawValue] as! Json }

/// The stages of the browser version.
private let goldenStages: [StageId] = [.snow, .sand, .tarmac]
private let roads = Dictionary(uniqueKeysWithValues: goldenStages.map { ($0, Road($0.definition.road)) })

private var worst: [String: Double] = [:]

private func check(_ name: String, _ found: [Double], _ wanted: [Double], within limit: Double, _ place: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
  XCTAssertEqual(found.count, wanted.count, "\(name) \(place())", file: file, line: line)
  for (a, b) in zip(found, wanted) {
    let difference = abs(a - b)
    worst[name] = max(worst[name] ?? 0, difference)
    if !(difference <= limit) { return XCTFail("\(name) \(place()): \(a) is not \(b)", file: file, line: line) }
  }
}

private func elements(_ matrix: simd_float4x4) -> [Double] {
  [matrix.columns.0, matrix.columns.1, matrix.columns.2, matrix.columns.3].flatMap { [Double($0.x), Double($0.y), Double($0.z), Double($0.w)] }
}

private func pack(_ state: VehicleState) -> [Double] {
  [
    state.x, state.y, state.z, state.yaw, state.pitch, state.roll, state.velocityX, state.velocityY, state.velocityZ,
    state.yawRate, state.steerAngle, Double(state.gear), state.rpm, state.offset, state.handbrake,
  ] + state.wheels.flatMap { [$0.compression, $0.slip, $0.spin] }
}

final class GoldenTests: XCTestCase {
  override func setUp() {
    continueAfterFailure = true
    worst = [:]
  }

  override func tearDown() {
    for (name, difference) in worst.sorted(by: { $0.key < $1.key }) { print("worst \(self.name) \(name) \(difference)") }
  }

  func testRandomAndNoise() {
    for entry in golden["random"] as! [Json] {
      let random = randomFrom(entry["seed"] as! Int)
      let wanted = numbers(entry["values"])
      check("random", wanted.map { _ in random() }, wanted, within: 1e-9)
    }
    for row in table(golden["noise"]) { check("noise", [noise(row[0], row[1]), forestDensityAt(row[0], row[1])], Array(row[2...]), within: 1e-9) }
  }

  func testRoad() {
    for id in goldenStages {
      let (road, wanted) = (roads[id]!, stage(id))
      check("finishArc", [road.finishArc], [wanted["finishArc"] as! Double], within: 2e-6)
      check("bends", road.bends.flatMap { [$0.start, $0.end, $0.middle, $0.sign, $0.radius] }, table(wanted["bends"]).flatMap { $0 }, within: 2e-6)
      check("jumps", road.jumps.flatMap { [$0.lip, $0.height, $0.ramp, $0.landing] }, table(wanted["jumps"]).flatMap { $0 }, within: 2e-6)
      let chicanes = road.chicanes.flatMap { [$0.entry.start, $0.entry.middle, $0.entry.sign, $0.exit.middle, $0.exit.end, $0.exit.sign] }
      check("chicanes", chicanes, table(wanted["chicanes"]).flatMap { $0 }, within: 2e-6)
      check("rails", road.rails.flatMap { [$0.start, $0.end, $0.side] }, table(wanted["rails"]).flatMap { $0 }, within: 2e-6)
      for row in table(wanted["rows"]) {
        let found = road.at(row[0])
        check("row", [found.x, found.heading, found.curvature, found.arc, found.elevation, found.camber, found.halfWidth], Array(row[1...]), within: 2e-6, "\(id) z \(row[0])")
      }
      for row in table(wanted["zAtArc"]) { check("zAtArc", [road.zAtArc(row[0])], [row[1]], within: 2e-6) }
      for row in table(wanted["places"]) {
        let place = road.locate(row[0], row[1])
        check("locate", [place.row.z, place.offset, place.distance], Array(row[2..<5]), within: 2e-6, "\(id) \(row)")
        check("height", [road.heightAt(row[0], row[1]), road.heightAt(row[0], row[1], 0.4)], Array(row[5..<7]), within: 2e-6, "\(id) \(row)")
        let isRailed = road.isRailed(place.row.arc, place.offset > 0 ? 1 : -1)
        XCTAssertEqual([road.isOpenGround(place), isRailed], [row[7] == 1, row[8] == 1], "\(id) \(row)")
      }
      let notes = PaceNotes(road).notes.map { note in
        [Double(note.id), note.start, note.end, Double([PaceNote.Kind.left, .right, .crest, .jump, .chicaneLeft, .chicaneRight].firstIndex(of: note.kind)!), Double(note.severity), note.isLong ? 1 : 0]
      }
      check("notes", notes.flatMap { $0 }, table(wanted["notes"]).flatMap { $0 }, within: 2e-6)
    }
  }

  func testAutopilotFinishesOnTheRoad() {
    for id in goldenStages {
      let (road, wanted) = (roads[id]!, stage(id))
      let vehicle = Vehicle(road: road, stage: id.definition)
      let seconds = table(wanted["autopilot"])
      var frames = 0
      var offRoad = 0
      while frames < 20000 {
        vehicle.update(1.0 / 60, driveAlongRoad(road, vehicle.state), [])
        frames += 1
        let row = road.locate(vehicle.state.x, vehicle.state.z).row
        if abs(vehicle.state.offset) > row.halfWidth { offRoad += 1 }
        if frames % 60 == 0, frames / 60 <= seconds.count {
          check("autopilot", pack(vehicle.state), seconds[frames / 60 - 1], within: 1e-4, "\(id) second \(frames / 60)")
        }
        if row.arc >= road.finishArc { break }
      }
      print("autopilot \(id) \(Double(frames) / 60) s, \(offRoad) frames off the road")
      XCTAssertEqual(frames, wanted["finishFrames"] as! Int)
      XCTAssertEqual(offRoad, 0)
    }
  }

  func testHalfCourses() {
    for id in goldenStages {
      let course = Course(stage: id, length: .half)
      let wanted = (golden["halves"] as! Json)[id.rawValue] as! Json
      let road = Road(course.browserRoad)
      check("half finishArc", [road.finishArc], [wanted["finishArc"] as! Double], within: 2e-6)
      for row in table(wanted["rows"]) {
        let found = road.at(row[0])
        check("half row", [found.x, found.elevation, found.halfWidth], Array(row[1...]), within: 2e-6, "\(course.name) z \(row[0])")
      }
      let vehicle = Vehicle(road: road, stage: id.definition)
      var frames = 0
      var offRoad = 0
      while frames < 20000 {
        vehicle.update(1.0 / 60, driveAlongRoad(road, vehicle.state), [])
        frames += 1
        let row = road.locate(vehicle.state.x, vehicle.state.z).row
        if abs(vehicle.state.offset) > row.halfWidth { offRoad += 1 }
        if row.arc >= road.finishArc { break }
      }
      print("autopilot \(course.name) \(Double(frames) / 60) s, \(offRoad) frames off the road")
      XCTAssertEqual(frames, wanted["finishFrames"] as! Int)
      XCTAssertEqual(offRoad, 0)
    }
  }

  func testHoldingBeforeTheStart() {
    for id in goldenStages {
      let vehicle = Vehicle(road: roads[id]!, stage: id.definition)
      for (tenth, wanted) in table(stage(id)["held"]).enumerated() {
        for _ in 0..<10 { vehicle.hold(1.0 / 60, Controls(throttle: 0.6, steer: 0.3)) }
        check("held", pack(vehicle.state), wanted, within: 1e-4, "\(id) \(tenth)")
      }
    }
  }

  func testGhostTrail() {
    for id in goldenStages {
      let (road, wanted) = (roads[id]!, stage(id)["ghost"] as! Json)
      let vehicle = Vehicle(road: road, stage: id.definition)
      var recorder = Recorder(vehicle.state)
      var time = 0.0
      while time < 40 {
        vehicle.update(1.0 / 60, driveAlongRoad(road, vehicle.state), [])
        time += 1.0 / 60
        recorder.record(time, vehicle.state)
      }
      let stored = encodeTrail(recorder.trail)
      XCTAssertEqual(stored, wanted["stored"] as! String)
      XCTAssertEqual(decodeTrail(stored, seconds: time + 1), [])
      XCTAssertEqual(decodeTrail(stored + ",x", seconds: time), [])
      let ghost = Ghost(decodeTrail(stored, seconds: time), road)
      for row in table(wanted["poses"]) {
        let found = ghost.poseAt(row[0]).map { [$0.pose.x, $0.pose.y, $0.pose.z, $0.pose.yaw, $0.pose.pitch, $0.pose.roll, $0.pose.steerAngle, $0.rolled] }
        check("ghost pose", found ?? [], Array(row[1...]), within: 1e-6, "\(id) \(row[0])")
      }
      for row in table(wanted["times"]) { check("ghost time", [ghost.timeAtArc(row[0])], [row[1]], within: 1e-6) }
    }
  }

  func testScriptedDriving() {
    let script = [
      Controls(throttle: 1), Controls(throttle: 1, steer: 0.6), Controls(throttle: 0.5, steer: 1, handbrake: 1), Controls(throttle: 1, steer: -0.5),
      Controls(brake: 1), Controls(brake: 1, steer: 0.3), Controls(throttle: 1, steer: -1), Controls(steer: 1, handbrake: 1),
    ]
    for id in goldenStages {
      let road = roads[id]!
      let vehicle = Vehicle(road: road, stage: id.definition)
      vehicle.placeOnRoad(300)
      let trees = (0..<30).map { index -> Collider in
        let z = 300 + Double(index) * 4
        return Collider(x: road.at(z).x + (index % 2 == 1 ? 5 : -5), z: z, radius: 0.3)
      }
      let wanted = table(stage(id)["scripted"])
      for frame in 0..<960 {
        vehicle.update(1.0 / 60, script[frame / 120], trees)
        if frame % 6 == 5 { check("scripted", pack(vehicle.state) + [vehicle.state.impact], wanted[frame / 6], within: 1e-4, "\(id) frame \(frame)") }
      }
    }
  }

  func testCatchingABrakeSlide() {
    for id in goldenStages {
      let road = roads[id]!
      let vehicle = Vehicle(road: road, stage: id.definition)
      for _ in 0..<480 { vehicle.update(1.0 / 60, driveAlongRoad(road, vehicle.state), []) }
      for (frame, wanted) in table(stage(id)["caught"]).enumerated() {
        vehicle.update(1.0 / 60, Controls(brake: 0.7, steer: frame / 30 % 2 == 1 ? -1 : 1), [])
        check("caught", pack(vehicle.state) + [vehicle.state.brakeSlide], wanted, within: 1e-4, "\(id) frame \(frame)")
      }
    }
  }
}

final class SceneGoldenTests: XCTestCase {
  private let geometries = golden["geometries"] as! [Json]
  private var compared: [ObjectIdentifier: Int] = [:]
  private var kept: [Geometry] = []

  override func setUp() { worst = [:] }

  override func tearDown() {
    for (name, difference) in worst.sorted(by: { $0.key < $1.key }) { print("worst \(self.name) \(name) \(difference)") }
    print("\(self.name) compared \(compared.count) geometries")
  }

  private func compare(_ name: String, _ found: VertexAttribute, _ expected: Json, _ place: String) {
    let (size, count) = (found.itemSize, found.count)
    XCTAssertEqual([size, count], [expected["itemSize"] as! Int, expected["count"] as! Int], "\(place) \(name)")
    if count != expected["count"] as! Int { return }
    let values = found.array.map(Double.init)
    let columns = (0..<size).map { axis in stride(from: axis, to: values.count, by: size).map { values[$0] } }
    check("\(name) mean", columns.map { $0.reduce(0, +) / Double(count) }, numbers(expected["mean"]), within: 1e-4, place)
    check("\(name) bounds", columns.map { $0.min()! } + columns.map { $0.max()! }, numbers(expected["min"]) + numbers(expected["max"]), within: 1e-3, "\(place) \(name)")
    let samples = (0..<24).flatMap { sample in Array(values[sample * count / 24 * size..<(sample * count / 24 + 1) * size]) }
    check("\(name) samples", samples, table(expected["samples"]).flatMap { $0 }, within: 1e-3, "\(place) \(name)")
  }

  private func compare(_ geometry: Geometry, _ index: Int, _ place: String) {
    if let known = compared[ObjectIdentifier(geometry)] { return XCTAssertEqual(known, index, "\(place) shares another geometry") }
    compared[ObjectIdentifier(geometry)] = index
    kept.append(geometry)
    let wanted = geometries[index]
    let attributes = wanted["attributes"] as! Json
    XCTAssertTrue(Set(attributes.keys).union(["uv"]).isSuperset(of: geometry.attributes.keys), place)
    for (name, value) in attributes {
      guard let found = geometry.attributes[name] else { return XCTFail("\(place) has no \(name)") }
      compare(name, found, value as! Json, place)
    }
    let sphere = geometry.boundingSphere
    check("sphere", [Double(sphere.centre.x), Double(sphere.centre.y), Double(sphere.centre.z), Double(sphere.radius)], numbers(wanted["sphere"]), within: 1e-3, place)
    guard let index = wanted["index"] as? Json else { return XCTAssertNil(geometry.index, place) }
    XCTAssertEqual(geometry.index?.array.reduce(Int32(7)) { $0 &* 31 &+ Int32(bitPattern: $1) }, (index["hash"] as! NSNumber).int32Value, "\(place) index")
  }

  private func compare(_ root: Node, _ wanted: Any?, _ place: String) {
    root.updateWorld()
    var found: [Mesh] = []
    root.traverse { if let mesh = $0 as? Mesh { found.append(mesh) } }
    let expected = wanted as! [Json]
    XCTAssertEqual(found.count, expected.count, place)
    for (index, (mesh, entry)) in zip(found, expected).enumerated() {
      let label = "\(place)/\(index)"
      compare(mesh.geometry, entry["geometry"] as! Int, label)
      check("world", elements(mesh.matrixWorld), numbers(entry["world"]), within: 1e-3, label)
      XCTAssertEqual(mesh.name, entry["name"] as! String, label)
      let flags = [mesh.visible, mesh.castShadow, mesh.receiveShadow]
      XCTAssertEqual(flags, ["visible", "castShadow", "receiveShadow"].map { entry[$0] as! Bool }, label)
      XCTAssertEqual(mesh.renderOrder, entry["renderOrder"] as! Int, label)
      let m = mesh.material
      let surface = [
        m.color.x, m.color.y, m.color.z, m.roughness, m.metalness, m.bumpScale, m.emissive.x, m.emissive.y, m.emissive.z, m.emissiveIntensity,
        m.clearcoat, m.clearcoatRoughness, m.opacity, m.alphaTest, m.polygonOffset,
      ].map(Double.init)
      let switches = [
        m.isTransparent, m.isDoubleSided, m.isUnlit, m.hasAlphaToCoverage, m.hasVertexColors, m.writesDepth,
        m.map != nil, m.normalMap != nil, m.roughnessMap != nil, m.bumpMap != nil, m.emissiveMap != nil,
      ].map { $0 ? 1.0 : 0 }
      check("material", surface + switches, numbers(entry["material"]), within: 1e-6, label)
      guard let instances = entry["matrices"] else { continue }
      let instanced = mesh as! InstancedMesh
      check("instances", instanced.matrices.flatMap(elements), table(instances).flatMap { $0 }, within: 1e-3, label)
      let colors = entry["colors"] as? [Any]
      XCTAssertEqual(instanced.colors == nil, colors == nil, label)
      guard let colors else { continue }
      check("instance colours", instanced.colors!.flatMap { [Double($0.x), Double($0.y), Double($0.z)] }, table(colors).flatMap { $0 }, within: 1e-6, label)
    }
  }

  func testCar() { compare(CarRig().root, golden["rig"], "car") }

  func testCockpitAndGhostCar() {
    let origin = Vector3(3, 4, 5)
    for id in goldenStages {
      let road = roads[id]!
      let vehicle = Vehicle(road: road, stage: id.definition)
      vehicle.placeOnRoad(300)
      let rig = CarRig()
      let cockpit = Cockpit(rig.car)
      cockpit.setVisible(true)
      let wanted = stage(id)["cockpit"] as! [Json]
      compared = [:]
      for frame in 0..<300 {
        var controls = driveAlongRoad(road, vehicle.state)
        controls.handbrake = frame > 200 && frame < 260 ? 1 : 0
        vehicle.update(1.0 / 60, controls, [])
        rig.update(vehicle.state, origin: origin, isBraking: false)
        cockpit.update(vehicle.state, delta: 1.0 / 60, handbrake: controls.handbrake)
        if frame % 60 != 59 { continue }
        compare(rig.root, wanted[frame / 60]["scene"], "\(id) cockpit \(frame)")
        rig.root.traverse { node in
          guard let mesh = node as? Mesh, case .cockpitDisplay(let readout) = mesh.material.variant else { return }
          check("readout", [readout.gear, readout.speed, readout.revs, readout.lights].map(Double.init), numbers(wanted[frame / 60]["readout"]), within: 0)
        }
      }

      let expected = stage(id)["ghost"] as! Json
      let ghost = Ghost(decodeTrail(expected["stored"] as! String, seconds: expected["seconds"] as! Double), road)
      let ghostCar = GhostCar(CarRig().car)
      compared = [:]
      for (time, scene) in zip([3.21, 17.7], expected["car"] as! [Any]) {
        let pose = ghost.poseAt(time)!
        let place = Vector3(pose.pose.x, pose.pose.y, pose.pose.z)
        ghostCar.update(pose, origin: origin, player: place + Vector3(4, -4, 0), camera: place + Vector3(-3, 3, -12))
        compare(ghostCar.root, scene, "\(id) ghost \(time)")
      }
      ghostCar.root.traverse { node in
        guard let mesh = node as? Mesh, mesh.renderOrder == 4, case .ghost(let glow) = mesh.material.variant else { return }
        check("ghost opacity", [Double(glow.opacity)], [expected["opacity"] as! Double], within: 1e-6)
      }
    }
  }

  func testRaceSavesTheBestAndItsGhost() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let suite = "powerstage.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer {
      defaults.removePersistentDomain(forName: suite)
      try? FileManager.default.removeItem(at: folder)
    }
    let course = Course(stage: .tarmac, length: .half)
    let stage = try Stage(.tarmac, Road(course.road))
    let race = Race(course, stage, Results(defaults: defaults, folder: folder))
    var counts: [Int] = []
    var splits: [Int] = []
    var total: Double?
    for _ in 0..<20000 where total == nil {
      switch race.update(1.0 / 60, driveAlongRoad(stage.road, stage.vehicle.state)) {
      case .count(let left): counts.append(left)
      case .split(let kilometre, _, _): splits.append(kilometre)
      case .finished(let seconds, let best):
        XCTAssertNil(best)
        total = seconds
      case .stranded, .shortcut: XCTFail("stranded")
      case .landed, .launched, nil: break
      }
      stage.rebase()
      stage.world.update(stage.vehicle.state.z, delta: 1.0 / 60)
    }
    XCTAssertEqual(counts, [4, 3, 2, 1, 0])
    XCTAssertEqual(splits, Array(1...Int(stage.road.finishArc / 1000)))
    XCTAssertEqual(total ?? 0, 94.95, accuracy: 0.5)

    let results = Results(defaults: defaults, folder: folder)
    let best = try XCTUnwrap(results.best(course))
    XCTAssertEqual(best.total, total)
    XCTAssertEqual(Double(best.trail.count), best.total * 12, accuracy: 2)
    XCTAssertNil(results.best(Course(stage: .tarmac, length: .full)))
    XCTAssertNil(results.best(Course(stage: .tarmac, length: .half, isNight: true)))
    let next = Race(course, stage, results)
    XCTAssertNotNil(next.ghostPose)
    XCTAssertEqual(next.gap ?? 1, 0, accuracy: 0.1)
  }

  func testChunks() throws {
    for id in goldenStages {
      let road = roads[id]!
      let plants = try createPlants(road, id)
      let scenery = try Scenery(road, id)
      let material = StandardMaterial()
      for wanted in stage(id)["chunks"] as! [Json] {
        let index = wanted["index"] as! Int
        let place = "\(id) \(index)"
        let planting = plants.createChunk(index)
        let sights = scenery.createChunk(index)
        planting.setDistance(100)
        sights.setDistance(index % 2 == 0 ? 30 : 100)
        compare(createTerrainChunk(road, index, material), wanted["terrain"], place + " terrain")
        compare(planting.group, wanted["plants"], place + " plants")
        compare(createRoadsideChunk(road, index, id), wanted["roadside"], place + " roadside")
        compare(sights.group, wanted["scenery"], place + " scenery")
        let colliders = (planting.colliders + sights.colliders).flatMap { [$0.x, $0.z, $0.radius] }
        check("colliders", colliders, table(wanted["colliders"]).flatMap { $0 }, within: 2e-6, place)
      }
    }
  }

  func testSprayWithSeededRandom() {
    for id in goldenStages {
      let road = roads[id]!
      let vehicle = Vehicle(road: road, stage: id.definition)
      let spray = Spray(sunDirection: SIMD3(0, 1, 0), look: id.definition.spray, random: randomFrom(7))
      let wanted = stage(id)["spray"] as! [[Json]]
      var origin = Vector3(3, 4, 5)
      for frame in 0..<900 {
        vehicle.update(1.0 / 60, driveAlongRoad(road, vehicle.state), [])
        if frame == 600 {
          spray.shift(Vector3(-20, 1, -30))
          origin = Vector3(23, 3, 35)
        }
        let camera = Vector3(vehicle.state.x, vehicle.state.y + 2, vehicle.state.z - 6) - origin
        spray.update(state: vehicle.state, delta: 1.0 / 60, origin: origin, halfWidth: road.locate(vehicle.state.x, vehicle.state.z).row.halfWidth, camera: camera, pixelScale: 900)
        if frame % 150 != 149 { continue }
        for (points, expected) in zip(spray.objects, wanted[frame / 150]) {
          for (name, value) in expected { compare("spray " + name, points.geometry.attributes[name]!, value as! Json, "\(id) frame \(frame)") }
        }
      }
    }
  }

  func testCamerasRigSkyAndTracks() throws {
    let origin = Vector3(3, 4, 5)
    for id in goldenStages {
      let (road, wanted) = (roads[id]!, stage(id))
      for (name, view) in [("chase", CameraView.chase), ("far", .far), ("bonnet", .bonnet), ("driver", .driver), ("trackside", .trackside), ("orbit", .orbit)] {
        let vehicle = Vehicle(road: road, stage: id.definition)
        let chase = ChaseCamera(road)
        chase.feel = .browser
        chase.camera.aspect = 16.0 / 9
        let list = table((wanted["cameras"] as! Json)[name])
        for frame in 0..<600 {
          vehicle.update(1.0 / 60, driveAlongRoad(road, vehicle.state), [])
          chase.update(state: vehicle.state, delta: 1.0 / 60, origin: origin, view: view)
          if frame % 60 != 59 { continue }
          let camera = chase.camera
          let found = [camera.position.x, camera.position.y, camera.position.z, camera.fov] + elements(camera.view) + elements(camera.projection)
          check("camera \(name)", found, list[frame / 60], within: 1e-4, "\(id) frame \(frame)")
        }
      }

      let vehicle = Vehicle(road: road, stage: id.definition)
      let rig = CarRig()
      let tracks = TyreTracks(road, id.definition.tracks)
      let poses = wanted["poses"] as! [Any]
      for frame in 0..<600 {
        let controls = driveAlongRoad(road, vehicle.state)
        vehicle.update(1.0 / 60, controls, [])
        tracks.update(vehicle.state, origin: Vector3())
        rig.update(vehicle.state, origin: origin, isBraking: controls.brake > 0.1)
        if frame % 60 != 59 { continue }
        rig.root.updateWorld()
        var found: [Double] = []
        rig.root.traverse { if let mesh = $0 as? Mesh { found += elements(mesh.matrixWorld) } }
        check("rig pose", found, table(poses[frame / 60]).flatMap { $0 }, within: 1e-4, "\(id) frame \(frame)")
      }
      compare(tracks.objects[2], wanted["trackRibbon"], "\(id) ribbon")
      let slider = Vehicle(road: road, stage: id.definition)
      slider.placeOnRoad(300)
      let slide = TyreTracks(road, id.definition.tracks)
      for frame in 0..<420 {
        var controls = driveAlongRoad(road, slider.state)
        controls.handbrake = frame > 300 ? 1 : 0
        slider.update(1.0 / 60, controls, [])
        slide.update(slider.state, origin: Vector3())
      }
      compare(slide.objects[2], wanted["slideRibbon"], "\(id) handbrake ribbon")

      let sky = try SkySetup(id.definition.sky)
      sky.followShadows(Vector3(12.3, 4.5, 678.9))
      let sun = sky.sky.sun
      let found = [sun.direction.x, sun.direction.y, sun.direction.z, sun.target.x, sun.target.y, sun.target.z, sky.sky.rotation].map(Double.init)
      check("sky", found, numbers(wanted["sky"]), within: 1e-4)
    }
  }
}
