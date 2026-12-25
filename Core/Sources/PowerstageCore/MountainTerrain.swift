import Foundation

private let TILE = 160.0
private let FINE = (cell: 4.0, split: 5, from: 10.5, tile: 75.0)
private let SPARSE = (cell: 16.0, block: 4)
private let HORIZON = (cell: 320.0, sunk: 25.0)
private let DETAIL_DISTANCE = 190.0
private let SNOW_LINE = (from: 400.0, to: 510.0)
private let TREE_LINE = (from: 760.0, to: 640.0)
private let LAST_RIDGE = (height: 980.0, roughness: 380.0)
private let FAR_AWAY: Float = 400

/// The corners of a piece of ground, each with what the ground shader needs.
private struct Patch {
  struct Point {
    var place = Vector3()
    var normal = Vector3()
    /// Snow, ice on the road, and forest.
    var cover = SIMD3<Float>()
    var side: Float = 0
    var along: Float = 0
  }

  var points: [Point] = []
  let origin: Vector3

  mutating func add(_ point: Point) -> UInt32 {
    points.append(point)
    return UInt32(points.count - 1)
  }

  /// A wall down from an edge hides the cracks to a neighbour that is drawn coarser. The ground lies to the left of the edge.
  mutating func hang(_ from: UInt32, _ to: UInt32, _ depth: Double) -> [UInt32] {
    let feet = [from, to].map { top -> UInt32 in
      var point = points[Int(top)]
      point.place.y -= depth
      return add(point)
    }
    return [from, feet[0], to, to, feet[0], feet[1]]
  }

  func mesh(_ index: IndexAttribute, _ material: StandardMaterial) -> Mesh {
    let geometry = Geometry()
    let wrapped = [origin.x, origin.z].map { ($0.truncatingRemainder(dividingBy: UV_PERIOD) + UV_PERIOD).truncatingRemainder(dividingBy: UV_PERIOD) }
    func fill(_ name: String, _ size: Int, _ values: (Point) -> [Double]) {
      var array: [Float] = []
      array.reserveCapacity(points.count * size)
      for point in points { array.append(contentsOf: values(point).map { Float($0) }) }
      geometry.setAttribute(name, VertexAttribute(array, itemSize: size))
    }
    fill("position", 3) { [$0.place.x - origin.x, $0.place.y, $0.place.z - origin.z] }
    fill("normal", 3) { [$0.normal.x, $0.normal.y, $0.normal.z] }
    fill("color", 3) { [Double($0.cover.x), Double($0.cover.y), Double($0.cover.z)] }
    fill("roadOffset", 1) { [Double($0.side)] }
    fill("roadAlong", 1) { [Double($0.along)] }
    fill("ground", 2) { [wrapped[0] + $0.place.x - origin.x, wrapped[1] + $0.place.z - origin.z] }
    geometry.index = index
    let mesh = Mesh(geometry, material)
    mesh.position = Vector3(origin.x, 0, origin.z)
    mesh.receiveShadow = true
    return mesh
  }
}

private struct Tile {
  let mesh: Mesh
  let near: IndexAttribute
  let far: IndexAttribute
}

/// The ground of a mountain road: squares of land that are all there from the start, finer where the road is, and the mountains around them.
final class MountainTerrain {
  let root = Node()
  private var tiles: [Tile] = []
  private let road: Road
  private let ground: MountainGround
  private let material: StandardMaterial

  init(_ road: Road, _ ground: MountainGround, _ material: StandardMaterial) {
    (self.road, self.ground, self.material) = (road, ground, material)
    let near = ground.landscape.near
    let (columns, rows) = (Int((near.highX - near.lowX) / TILE), Int((near.highZ - near.lowZ) / TILE))
    let isFine = (0..<columns * rows).map { isNearRoad($0 % columns, $0 / columns) }
    let fine = isFine.indices.filter { isFine[$0] }
    tiles = concurrentMap(fine.count) { fineTile(fine[$0] % columns, fine[$0] / columns) }
    let (across, down) = ((columns + SPARSE.block - 1) / SPARSE.block, (rows + SPARSE.block - 1) / SPARSE.block)
    let blocks = concurrentMap(across * down) { block -> Mesh? in
      let (left, top) = (block % across * SPARSE.block, block / across * SPARSE.block)
      let own = (top..<min(rows, top + SPARSE.block)).flatMap { row in (left..<min(columns, left + SPARSE.block)).map { (column: $0, row: row) } }
      return sparseBlock(own.filter { !isFine[$0.row * columns + $0.column] })
    }
    root.add(tiles.map(\.mesh))
    root.add(blocks.compactMap { $0 })
    root.add(horizon())
  }

  func update(_ x: Double, _ z: Double) {
    for tile in tiles {
      let distance = hypot(tile.mesh.position.x + TILE / 2 - x, tile.mesh.position.z + TILE / 2 - z)
      tile.mesh.geometry.index = distance < DETAIL_DISTANCE ? tile.near : tile.far
    }
  }

  private func away(_ column: Int, _ row: Int) -> Double {
    Double(ground.away[max(0, min(ground.rows - 1, row)) * ground.columns + max(0, min(ground.columns - 1, column))])
  }

  private func isNearRoad(_ column: Int, _ row: Int) -> Bool {
    let size = Int(TILE / FINE.cell)
    return (0...size).contains { down in (0...size).contains { away(column * size + $0, row * size + down) < min(FINE.tile, 59) } }
  }

  /// Column and row count in cells of the ground's grid.
  private func isSplit(_ column: Int, _ row: Int) -> Bool {
    min(away(column, row), away(column + 1, row), away(column, row + 1), away(column + 1, row + 1)) < FINE.from
  }

  private func survey(_ x: Double, _ z: Double, _ reach: Double) -> Patch.Point {
    let place = road.locate(x, z)
    let height = road.heightFrom(place, x, z, 1)
    let slopeX = (road.heightAt(x + reach, z) - road.heightAt(x - reach, z)) / (2 * reach)
    let slopeZ = (road.heightAt(x, z + reach) - road.heightAt(x, z - reach)) / (2 * reach)
    let halfWidth = place.row.halfWidth
    // Shifted by the same amount all around the painted edge, which these triangles would otherwise bend.
    let warped = place.distance - (halfWidth - ROAD_HALF_WIDTH) * smoothstep(0.8, halfWidth - 1.2, place.distance)
    return Patch.Point(
      place: Vector3(x, height, z), normal: Vector3(-slopeX, 1, -slopeZ).normalized,
      cover: SIMD3(snowAt(x, z, height), Float(place.row.ice * smoothstep(halfWidth + 3, halfWidth, place.distance)), forestAt(x, z, height, place.distance)),
      side: Float(jsSign(place.offset) * warped), along: Float(place.row.arc))
  }

  private func snowAt(_ x: Double, _ z: Double, _ height: Double) -> Float {
    Float(smoothstep(SNOW_LINE.from, SNOW_LINE.to, height + 45 * noise(x / 60 + 5, z / 60) + 20 * noise(x / 17, z / 17)))
  }

  private func forestAt(_ x: Double, _ z: Double, _ height: Double, _ distance: Double) -> Float {
    Float(smoothstep(-0.1, 0.35, forestDensityAt(x, z) + 0.25) * smoothstep(TREE_LINE.from, TREE_LINE.to, height) * smoothstep(8, 16, distance))
  }

  private func fineTile(_ column: Int, _ row: Int) -> Tile {
    let size = Int(TILE / FINE.cell)
    let (split, width) = (FINE.split, size * FINE.split + 1)
    let (firstColumn, firstRow) = (column * size, row * size)
    let (lowX, lowZ) = (ground.lowX + Double(column) * TILE, ground.lowZ + Double(row) * TILE)
    var patch = Patch(origin: Vector3(lowX, 0, lowZ))
    var known = [Int32](repeating: -1, count: width * width)
    var plain = [Int32](repeating: -1, count: (size + 1) * (size + 1))
    let splits = (-1...size).map { down in (-1...size).map { isSplit(firstColumn + $0, firstRow + down) } }
    func splitAt(_ across: Int, _ down: Int) -> Bool { splits[down + 1][across + 1] }

    func fine(_ i: Int, _ j: Int) -> UInt32 {
      if known[j * width + i] >= 0 { return UInt32(known[j * width + i]) }
      let step = FINE.cell / Double(split)
      let (cellX, cellZ) = (min(size - 1, i / split), min(size - 1, j / split))
      let isOnColumn = i % split == 0
      let isOnRow = j % split == 0
      let isBesidePlain = isOnColumn != isOnRow && !(isOnColumn ? splitAt(i / split - 1, cellZ) && splitAt(i / split, cellZ) : splitAt(cellX, j / split - 1) && splitAt(cellX, j / split))
      let point: Patch.Point
      if isBesidePlain {
        // The neighbour has a straight edge here.
        let (from, to) = isOnColumn ? (fine(i, cellZ * split), fine(i, (cellZ + 1) * split)) : (fine(cellX * split, j), fine((cellX + 1) * split, j))
        let share = Double(isOnColumn ? j % split : i % split) / Double(split)
        let (a, b) = (patch.points[Int(from)], patch.points[Int(to)])
        point = Patch.Point(
          place: a.place + (b.place - a.place) * share, normal: (a.normal + (b.normal - a.normal) * share).normalized,
          cover: a.cover + (b.cover - a.cover) * Float(share), side: a.side + (b.side - a.side) * Float(share), along: a.along + (b.along - a.along) * Float(share))
      } else {
        point = survey(lowX + Double(i) * step, lowZ + Double(j) * step, isOnColumn && isOnRow ? 0.8 : 0.4)
      }
      let index = patch.add(point)
      known[j * width + i] = Int32(index)
      return index
    }

    // Away from the road only the distance counts: between two legs the side would jump from left to right and draw a road there.
    func coarse(_ across: Int, _ down: Int) -> UInt32 {
      let slot = down * (size + 1) + across
      if plain[slot] >= 0 { return UInt32(plain[slot]) }
      var point = survey(lowX + Double(across) * FINE.cell, lowZ + Double(down) * FINE.cell, 2)
      point.side = abs(point.side)
      let index = patch.add(point)
      plain[slot] = Int32(index)
      return index
    }

    var (near, far): ([UInt32], [UInt32]) = ([], [])
    func cover(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) -> [UInt32] { [a, c, b, b, c, d] }
    for down in 0..<size {
      for across in 0..<size {
        guard splitAt(across, down) else {
          let square = cover(coarse(across, down), coarse(across + 1, down), coarse(across, down + 1), coarse(across + 1, down + 1))
          near += square
          far += square
          continue
        }
        let (i, j) = (across * split, down * split)
        for v in j..<j + split { for u in i..<i + split { near += cover(fine(u, v), fine(u + 1, v), fine(u, v + 1), fine(u + 1, v + 1)) } }
        far += cover(fine(i, j), fine(i + split, j), fine(i, j + split), fine(i + split, j + split))
      }
    }
    for cell in 0..<size {
      let edges = [((cell + 1, 0), (cell, 0), (cell, 0)), ((cell, size), (cell + 1, size), (cell, size - 1)), ((0, cell), (0, cell + 1), (0, cell)), ((size, cell + 1), (size, cell), (size - 1, cell))]
      for (from, to, inside) in edges {
        guard splitAt(inside.0, inside.1) else {
          let wall = patch.hang(coarse(from.0, from.1), coarse(to.0, to.1), 4)
          near += wall
          far += wall
          continue
        }
        let (stepX, stepZ) = (to.0 - from.0, to.1 - from.1)
        for part in 0..<split {
          near += patch.hang(fine(from.0 * split + stepX * part, from.1 * split + stepZ * part), fine(from.0 * split + stepX * (part + 1), from.1 * split + stepZ * (part + 1)), 4)
        }
        far += patch.hang(fine(from.0 * split, from.1 * split), fine(to.0 * split, to.1 * split), 4)
      }
    }
    let indexes = (near: IndexAttribute(near, itemSize: 1), far: IndexAttribute(far, itemSize: 1))
    return Tile(mesh: patch.mesh(indexes.near, material), near: indexes.near, far: indexes.far)
  }

  private func sparseBlock(_ squares: [(column: Int, row: Int)]) -> Mesh? {
    guard let first = squares.first else { return nil }
    let size = Int(TILE / SPARSE.cell)
    var patch = Patch(origin: Vector3(ground.lowX + Double(first.column) * TILE, 0, ground.lowZ + Double(first.row) * TILE))
    var indices: [UInt32] = []
    for square in squares {
      let (lowX, lowZ) = (ground.lowX + Double(square.column) * TILE, ground.lowZ + Double(square.row) * TILE)
      let corners = (0...size).map { down in
        (0...size).map { across -> UInt32 in
          var point = survey(lowX + Double(across) * SPARSE.cell, lowZ + Double(down) * SPARSE.cell, SPARSE.cell / 2)
          point.side = abs(point.side)
          return patch.add(point)
        }
      }
      for down in 0..<size {
        for across in 0..<size {
          let (a, b, c, d) = (corners[down][across], corners[down][across + 1], corners[down + 1][across], corners[down + 1][across + 1])
          indices += [a, c, b, b, c, d]
        }
      }
      for cell in 0..<size {
        indices += patch.hang(corners[0][cell + 1], corners[0][cell], 25) + patch.hang(corners[size][cell], corners[size][cell + 1], 25)
        indices += patch.hang(corners[cell][0], corners[cell + 1][0], 25) + patch.hang(corners[cell + 1][size], corners[cell][size], 25)
      }
    }
    return patch.mesh(IndexAttribute(indices, itemSize: 1), material)
  }

  /// Runs on a little below the squares, so that no gap opens to them. It ends in a ridge that hides the ground of the sky picture.
  private func horizon() -> Mesh {
    let (near, far) = (ground.landscape.near, ground.landscape.far)
    let step = HORIZON.cell
    let firstX = near.lowX - floor((near.lowX - far.lowX) / step) * step
    let firstZ = near.lowZ - floor((near.lowZ - far.lowZ) / step) * step
    let (columns, rows) = (Int((far.highX - firstX) / step), Int((far.highZ - firstZ) / step))
    var patch = Patch(origin: Vector3(firstX, 0, firstZ))
    func depth(_ x: Double, _ z: Double) -> Double { min(x - near.lowX, near.highX - x, z - near.lowZ, near.highZ - z) }

    let corners = (0...rows).map { row in
      (0...columns).map { column -> UInt32 in
        let (x, z) = (firstX + Double(column) * step, firstZ + Double(row) * step)
        let rise = 1 - Double(min(row, column, rows - row, columns - column)) * 0.22
        let land = ground.landscape.at(x, z)
        let height = rise > 0 ? max(land, rise * (LAST_RIDGE.height + LAST_RIDGE.roughness * (noise(x / 1900, z / 1900) + 0.35 * noise(x / 700, z / 700)))) : land
        let slopeX = (ground.landscape.at(x + 60, z) - ground.landscape.at(x - 60, z)) / 120
        let slopeZ = (ground.landscape.at(x, z + 60) - ground.landscape.at(x, z - 60)) / 120
        return patch.add(Patch.Point(
          place: Vector3(x, height - (depth(x, z) > 0 ? HORIZON.sunk : 0), z), normal: Vector3(-slopeX, 1, -slopeZ).normalized,
          cover: SIMD3(snowAt(x, z, height), 0, forestAt(x, z, height, .infinity)), side: FAR_AWAY))
      }
    }
    var indices: [UInt32] = []
    for row in 0..<rows {
      for column in 0..<columns {
        if depth(firstX + (Double(column) + 0.5) * step, firstZ + (Double(row) + 0.5) * step) > step { continue }
        let (a, b, c, d) = (corners[row][column], corners[row][column + 1], corners[row + 1][column], corners[row + 1][column + 1])
        indices += [a, c, b, b, c, d]
      }
    }
    return patch.mesh(IndexAttribute(indices, itemSize: 1), material)
  }
}
