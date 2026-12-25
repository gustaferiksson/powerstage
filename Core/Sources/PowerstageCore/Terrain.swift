import Foundation

let CHUNK_LENGTH = 40.0
private let ROWS = 50
private let ROW_STEP = CHUNK_LENGTH / Double(ROWS)
let UV_PERIOD = 120.0
private let MAX_OFFSET = 430.0
private let PLAIN_ROAD = 1.6

private let columns: [Double] = {
  var half: [Double] = []
  var (offset, step) = (0.0, 0.2)
  while offset < MAX_OFFSET {
    half.append(offset)
    if offset > 6.4 { step *= 1.13 }
    offset += step
  }
  return half.dropFirst().reversed().map { -$0 } + half
}()

/// Leaving out rows opens no cracks, because neighbouring chunks share a whole row.
private func gridIndex(rowStep: Int) -> IndexAttribute {
  var indices: [UInt32] = []
  for row in stride(from: 0, to: ROWS, by: rowStep) {
    for column in 0..<columns.count - 1 {
      let a = UInt32(row * columns.count + column)
      let c = a + UInt32(columns.count * rowStep)
      indices += [a, c, a + 1, a + 1, c, c + 1]
    }
  }
  return IndexAttribute(indices, itemSize: 1)
}

let terrainIndex = gridIndex(rowStep: 1)
let distantTerrainIndex = gridIndex(rowStep: 5)

func createTerrainChunk(_ road: Road, _ index: Int, _ material: StandardMaterial) -> Mesh {
  let startZ = Double(index) * CHUNK_LENGTH
  let originX = road.at(startZ).x
  let width = columns.count
  let rows = (0..<ROWS + 3).map { road.at(startZ + Double($0 - 1) * ROW_STEP) }

  var xs = [Double](repeating: 0, count: rows.count * width)
  var ys = xs
  var sides = [Float](repeating: 0, count: rows.count * width)
  var (alongs, tracks) = (sides, sides)
  for (rowIndex, row) in rows.enumerated() {
    for (column, offset) in columns.enumerated() {
      let vertex = rowIndex * width + column
      let stretch = 1 / row.cos + (1 - 1 / row.cos) * smoothstep(10, 160, abs(offset))
      let side = jsSign(offset) * smoothstep(1.4, ROAD_HALF_WIDTH, abs(offset))
      let x = row.x + (offset + side * (row.halfWidth - ROAD_HALF_WIDTH)) * stretch
      let place = road.locate(x, row.z)
      xs[vertex] = x - originX
      ys[vertex] = road.heightFrom(place, x, row.z, 1)
      let halfWidth = place.row.halfWidth
      let warped = place.distance - (halfWidth - ROAD_HALF_WIDTH) * smoothstep(PLAIN_ROAD, halfWidth, place.distance)
      sides[vertex] = Float(jsSign(offset) * warped)
      alongs[vertex] = Float(place.row.arc)
      tracks[vertex] = Float(place.offset - road.drivingLine(at: place.row.arc))
    }
  }

  let count = (ROWS + 1) * width
  var positions = [Float](repeating: 0, count: count * 3)
  var normals = positions
  var ground = [Float](repeating: 0, count: count * 2)
  let wrappedX = (originX.truncatingRemainder(dividingBy: UV_PERIOD) + UV_PERIOD).truncatingRemainder(dividingBy: UV_PERIOD)
  let wrappedZ = (startZ.truncatingRemainder(dividingBy: UV_PERIOD) + UV_PERIOD).truncatingRemainder(dividingBy: UV_PERIOD)

  for row in 0...ROWS {
    for column in 0..<width {
      let source = (row + 1) * width + column
      let vertex = row * width + column
      let left = column == 0 ? source : source - 1
      let right = column == width - 1 ? source : source + 1

      let alongX = (ys[right] - ys[left]) / (xs[right] - xs[left])
      let shear = xs[source + width] - xs[source - width]
      let alongZ = (ys[source + width] - ys[source - width] - alongX * shear) / (2 * ROW_STEP)
      let length = (alongX * alongX + 1 + alongZ * alongZ).squareRoot()
      let z = Double(row) * ROW_STEP

      positions[vertex * 3] = Float(xs[source])
      positions[vertex * 3 + 1] = Float(ys[source])
      positions[vertex * 3 + 2] = Float(z)
      normals[vertex * 3] = Float(-alongX / length)
      normals[vertex * 3 + 1] = Float(1 / length)
      normals[vertex * 3 + 2] = Float(-alongZ / length)
      ground[vertex * 2] = Float(wrappedX + xs[source])
      ground[vertex * 2 + 1] = Float(wrappedZ + z)
    }
  }

  let geometry = Geometry()
  geometry.setAttribute("position", VertexAttribute(positions, itemSize: 3))
  geometry.setAttribute("normal", VertexAttribute(normals, itemSize: 3))
  geometry.setAttribute("roadOffset", VertexAttribute(Array(sides[width..<width + count]), itemSize: 1))
  geometry.setAttribute("roadAlong", VertexAttribute(Array(alongs[width..<width + count]), itemSize: 1))
  switch material.variant {
  case .gravelGround, .frostGround: geometry.setAttribute("trackOffset", VertexAttribute(Array(tracks[width..<width + count]), itemSize: 1))
  default: break
  }
  geometry.setAttribute("ground", VertexAttribute(ground, itemSize: 2))
  geometry.index = terrainIndex

  let mesh = Mesh(geometry, material)
  mesh.position = Vector3(originX, 0, startZ)
  mesh.receiveShadow = true
  return mesh
}
