import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PowerstageCore

private func milliseconds(_ work: () throws -> Void) rethrows -> Double {
  let clock = ContinuousClock()
  let taken = try clock.measure(work)
  return Double(taken.components.seconds) * 1000 + Double(taken.components.attoseconds) / 1e15
}

final class MeasureTests: XCTestCase {
  func testTimings() throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["POWERSTAGE_MEASURE"] != nil)
    print("measure car rig \(milliseconds { _ = CarRig() }) ms")
    for id in StageId.allCases {
      var made: Road?
      print("measure \(id) road \(milliseconds { made = Road(id.definition.road) }) ms")
      let road = made!
      let material = StandardMaterial()
      var terrain: [Double] = []
      for index in 0..<90 { terrain.append(milliseconds { _ = createTerrainChunk(road, index, material) }) }
      var plants: Plants = Desert(road)
      print("measure \(id) plants load \(try milliseconds { plants = try createPlants(road, id) }) ms")
      var scenery: Scenery?
      print("measure \(id) scenery load \(try milliseconds { scenery = try Scenery(road, id) }) ms")
      let planted = (0..<90).map { index in milliseconds { _ = plants.createChunk(index) } }
      let roadside = (0..<90).map { index in milliseconds { _ = createRoadsideChunk(road, index, id) } }
      let sights = (0..<90).map { index in milliseconds { _ = scenery!.createChunk(index) } }
      let whole = (0..<90).map { terrain[$0] + planted[$0] + roadside[$0] + sights[$0] }
      for (name, times) in [("terrain", terrain), ("plants", planted), ("roadside", roadside), ("scenery", sights), ("whole chunk", whole)] {
        print("measure \(id) \(name) mean \(times.reduce(0, +) / 90) ms, worst \(times.max()!) ms")
      }

      var loaded: Stage?
      print("measure \(id) stage load \(try milliseconds { loaded = try Stage(id, road) }) ms")
      let sideBySide = try milliseconds {
        let rig = BackgroundTask { CarRig() }
        loaded = try Stage(id, road)
        _ = try rig.value()
      }
      print("measure \(id) stage and car load side by side \(sideBySide) ms")
      let stage = loaded!
      stage.world.prepareChunk = { chunk in
        for node in chunk.nodes { node.traverse { _ = ($0 as? Mesh)?.geometry.boundingSphere } }
      }
      print("measure \(id) fill 21 chunks \(milliseconds { stage.world.fill(20) }) ms")
      var parts = [String: Double]()
      func time(_ name: String, _ work: () -> Void) { parts[name, default: 0] += milliseconds(work) }
      let rig = CarRig()
      for _ in 0..<3600 {
        let state = stage.vehicle.state
        var controls = Controls()
        time("driver") { controls = driveAlongRoad(road, state) }
        time("physics") { stage.vehicle.update(1.0 / 60, controls, stage.world.treesNear(state.z)) }
        stage.rebase()
        time("world.update") { stage.world.update(state.z, delta: 1.0 / 60) }
        time("rig") { rig.update(stage.vehicle.state, origin: stage.origin, isBraking: false) }
        time("tracks") { stage.tracks.update(stage.vehicle.state, origin: stage.origin) }
        time("camera") { stage.chase.update(state: stage.vehicle.state, delta: 1.0 / 60, origin: stage.origin, view: .chase) }
        time("spray") { stage.spray.update(state: stage.vehicle.state, delta: 1.0 / 60, origin: stage.origin, halfWidth: 3.7, camera: stage.chase.camera.position, pixelScale: 900) }
        time("updateWorld") { stage.scene.updateWorld() }
      }
      for (name, total) in parts.sorted(by: { $0.value > $1.value }) { print("measure \(id) frame \(name) \(total / 3600) ms") }
    }
  }

  func testWriteTextures() throws {
    guard let folder = ProcessInfo.processInfo.environment["POWERSTAGE_TEXTURES"] else { throw XCTSkip("No folder") }
    var seen: [Texture] = []
    func save(_ name: String, _ texture: Texture?) {
      guard let texture, !seen.contains(where: { $0 === texture }) else { return }
      seen.append(texture)
      let url = URL(fileURLWithPath: folder).appendingPathComponent(name + ".png")
      let target = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
      CGImageDestinationAddImage(target, texture.image, nil)
      CGImageDestinationFinalize(target)
    }
    func walk(_ prefix: String, _ root: Node) {
      var index = 0
      root.traverse { object in
        guard let material = (object as? Mesh)?.material else { return }
        index += 1
        save("\(prefix)-\(index)-map", material.map)
        save("\(prefix)-\(index)-bumpMap", material.bumpMap)
        save("\(prefix)-\(index)-emissiveMap", material.emissiveMap)
      }
    }
    save("spray-puff", paintPuff(randomFrom(4)))
    let rig = CarRig()
    walk("rig", rig.root)
    _ = Cockpit(rig.car)
    walk("cockpit", rig.root)
    for id in StageId.allCases {
      let road = Road(id.definition.road)
      let plants = try createPlants(road, id)
      for index in 0..<20 { walk("plants-\(id)\(index)", plants.createChunk(index).group) }
      walk("tracks-\(id)", TyreTracks(road, id.definition.tracks).objects[0])
      for index in 0..<100 { walk("roadside-\(id)\(index)", createRoadsideChunk(road, index, id)) }
      let scenery = try Scenery(road, id)
      for index in 0..<110 { walk("scenery-\(id)\(index)", scenery.createChunk(index).group) }
    }
  }
}
