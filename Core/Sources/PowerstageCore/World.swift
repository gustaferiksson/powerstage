import Foundation

private let CHUNKS_AHEAD = 17
private let CHUNKS_BEHIND = 3
private let LONGEST_FRAME = 0.05
private let ANISOTROPY = 6
/// How far the plants and signs of a mountain road are seen, in a straight line.
private let MOUNTAIN_VIEW = 350.0

/// Not in the browser version: from here the ground is drawn with a fifth of its rows, which the Apple TV needs.
private let GROUND_DETAIL_DISTANCE = 110.0

public final class Chunk {
  public let index: Int
  public let nodes: [Node]
  let colliders: [Collider]
  private let ground: Mesh?
  private let plants: Planting
  private let sights: Sights

  fileprivate init(index: Int, road: Road, stage: StageId, terrainMaterial: StandardMaterial, plants: Plants, scenery: Scenery) {
    self.index = index
    self.plants = plants.createChunk(index)
    sights = scenery.createChunk(index)
    ground = road.ground == nil ? createTerrainChunk(road, index, terrainMaterial) : nil
    nodes = [ground, self.plants.group, createRoadsideChunk(road, index, stage), sights.group].compactMap { $0 }
    colliders = self.plants.colliders + sights.colliders
    for node in nodes { node.traverse { _ = ($0 as? Mesh)?.boundingSphere } }
  }

  fileprivate func setDistance(_ distance: Double) {
    ground?.geometry.index = distance > GROUND_DETAIL_DISTANCE ? distantTerrainIndex : terrainIndex
    plants.setDistance(distance)
    sights.setDistance(distance)
  }
}

func createPlants(_ road: Road, _ stage: StageId) throws -> Plants {
  switch stage {
  case .snow, .frost: try Forest(road, snowfall: 420, foliage: Color(1, 1, 1))
  case .vargasen: try Forest(road, snowfall: 420, foliage: Color(1, 1, 1), nearTrees: 180, farTrees: 120)
  case .sand: Desert(road)
  case .tarmac, .pasture: try Forest(road, snowfall: 0, foliage: Color(1.15, 1.6, 0.95))
  case .turini: try Forest(road, snowfall: 60, foliage: Color(0.95, 1.2, 0.9), shapes: Array(FIRS.prefix(2)), nearTrees: 200, farTrees: 200)
  case .ouninpohja: try Forest(road, snowfall: 0, foliage: Color(1.2, 1.55, 1.05), shapes: PINES, nearTrees: 185, farTrees: 140)
  }
}

public final class World {
  public let root = Node()
  public private(set) var time = 0.0
  // Runs before the scene sees the chunk, on several threads at once during fill.
  public var prepareChunk: ((Chunk) -> Void)?
  private let road: Road
  private let mountain: MountainTerrain?
  private let build: (Int) -> Chunk
  private let queue = DispatchQueue(label: "powerstage.world", qos: .userInitiated)
  private let finishedLock = NSLock()
  private var finished: [Chunk] = []
  private var building: Int?
  private var chunks: [Int: Chunk] = [:]

  public init(_ road: Road, _ stage: StageId) throws {
    let planting = BackgroundTask { try createPlants(road, stage) }
    let scenery = try Scenery(road, stage)
    let plants = try planting.value()
    let terrainMaterial = try createGroundMaterial(stage, anisotropy: ANISOTROPY)
    self.road = road
    mountain = road.ground.map { MountainTerrain(road, $0, terrainMaterial) }
    if let mountain { root.add(mountain.root) }
    build = { Chunk(index: $0, road: road, stage: stage, terrainMaterial: terrainMaterial, plants: plants, scenery: scenery) }
  }

  public func fill(_ z: Double) {
    let wanted = missing(z)
    let built = concurrentMap(wanted.count) { slot in
      let chunk = build(wanted[slot])
      prepareChunk?(chunk)
      return chunk
    }
    for chunk in built { add(chunk) }
    update(z, delta: 0)
  }

  public func update(_ z: Double, delta: Double) {
    time += min(LONGEST_FRAME, delta)
    adoptFinished()
    let wanted = Set(wanted(z))
    for (index, chunk) in chunks where !wanted.contains(index) {
      for node in chunk.nodes { root.remove(node) }
      chunks[index] = nil
    }
    if building == nil, let index = missing(z).first { request(index) }
    for (index, chunk) in chunks { chunk.setDistance(distance(index, z)) }
    if let mountain, case let row = road.at(z) { mountain.update(row.x, row.z) }
  }

  public func treesNear(_ z: Double) -> [Collider] {
    if mountain != nil { return chunks.values.filter { distance($0.index, z) < 1.75 * CHUNK_LENGTH }.flatMap(\.colliders) }
    let current = Int(floor(z / CHUNK_LENGTH))
    return (current - 1...current + 1).flatMap { chunks[$0]?.colliders ?? [] }
  }

  private func distance(_ index: Int, _ z: Double) -> Double {
    let middle = (Double(index) + 0.5) * CHUNK_LENGTH
    if mountain == nil { return abs(middle - z) }
    let (there, here) = (road.at(middle), road.at(z))
    return hypot(there.x - here.x, there.z - here.z)
  }

  private func wanted(_ z: Double) -> [Int] {
    let current = Int(floor(z / CHUNK_LENGTH))
    if mountain == nil { return Array(current - CHUNKS_BEHIND...current + CHUNKS_AHEAD) }
    return (Int(road.stations.lowerBound / CHUNK_LENGTH)...Int(road.stations.upperBound / CHUNK_LENGTH) - 1).filter { distance($0, z) < MOUNTAIN_VIEW }
  }

  private func missing(_ z: Double) -> [Int] {
    let current = Int(floor(z / CHUNK_LENGTH))
    let missing = wanted(z).filter { chunks[$0] == nil }
    return mountain == nil ? missing.sorted { abs($0 - current) < abs($1 - current) } : missing.sorted { distance($0, z) < distance($1, z) }
  }

  private func request(_ index: Int) {
    building = index
    let (build, prepare) = (self.build, prepareChunk)
    queue.async { [weak self] in
      let chunk = build(index)
      prepare?(chunk)
      self?.finishedLock.withLock { self?.finished.append(chunk) }
    }
  }

  private func adoptFinished() {
    let ready = finishedLock.withLock { () -> [Chunk] in
      defer { finished.removeAll() }
      return finished
    }
    for chunk in ready {
      if chunk.index == building { building = nil }
      if chunks[chunk.index] == nil { add(chunk) }
    }
  }

  private func add(_ chunk: Chunk) {
    chunks[chunk.index] = chunk
    root.add(chunk.nodes)
  }
}
