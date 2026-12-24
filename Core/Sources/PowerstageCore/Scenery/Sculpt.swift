import Foundation

func smoothUnion(_ a: Double, _ b: Double, _ blend: Double) -> Double {
  let mixing = max(0, min(1, 0.5 + 0.5 * (b - a) / blend))
  return b * (1 - mixing) + a * mixing - blend * mixing * (1 - mixing)
}

func taperedCapsule(_ point: Vector3, _ from: Vector3, _ to: Vector3, _ startRadius: Double, _ endRadius: Double) -> Double {
  let axis = to - from
  let away = point - from
  let t = max(0, min(1, away.dot(axis) / axis.dot(axis)))
  return (away - axis * t).length - (startRadius + (endRadius - startRadius) * t)
}

func ellipsoid(_ point: Vector3, _ centre: Vector3, _ radii: Vector3) -> Double {
  (((point - centre) / radii).length - 1) * radii.min()
}

struct Sculpture {
  let cell: Double
  let from: Vector3
  let to: Vector3
  let distance: (Vector3) -> Double
  var garment: ((Vector3) -> SIMD4<Float>)?
}

private let STEEPEST = 1.6
private let CORNERS = (0..<8).map { SIMD3($0 & 1, ($0 >> 1) & 1, $0 >> 2) }
private let EDGES = (0..<8).flatMap { corner in [1, 2, 4].filter { corner & $0 == 0 }.map { (corner, corner | $0) } }

func sculpt(_ sculpture: Sculpture) -> Geometry {
  let (size, from, distance) = (sculpture.cell, sculpture.from, sculpture.distance)
  let span = ((sculpture.to - from) / size).rounded(.up)
  let (columns, rows, layers) = (Int(span.x), Int(span.y), Int(span.z))
  let strides = [1, columns, columns * rows]
  var field = [Float](repeating: 0, count: strides[2] * layers)
  var start = 0
  while start < field.count {
    let column = start % columns
    let place = Vector3(Double(column), Double(start / columns % rows), Double(start / strides[2]))
    let value = distance(from + place * size)
    let run = min(columns - column, max(1, Int(abs(value) / (size * STEEPEST))))
    for cell in start..<start + run { field[cell] = Float(value) }
    start += run
  }

  let cornerOffsets = CORNERS.map { $0.x + $0.y * strides[1] + $0.z * strides[2] }
  let step = min(0.02, size * 0.3)
  func slope(_ point: Vector3, _ axis: Vector3) -> Double { distance(point + axis * step) - distance(point - axis * step) }
  var vertexOf = [Int](repeating: -1, count: field.count)
  var arrays = MeshArrays()
  var garments: [Float] = []

  for z in 1..<layers - 1 {
    for y in 1..<rows - 1 {
      for x in 1..<columns - 1 {
        let cell = x + y * strides[1] + z * strides[2]
        let isInside = field[cell] < 0
        if !cornerOffsets.contains(where: { (field[cell + $0] < 0) != isInside }) { continue }

        let values = cornerOffsets.map { Double(field[cell + $0]) }
        var centre = Vector3()
        var crossings = 0.0
        for (a, b) in EDGES where (values[a] < 0) != (values[b] < 0) {
          let t = values[a] / (values[a] - values[b])
          let corner = Vector3(CORNERS[a])
          centre += corner + (Vector3(CORNERS[b]) - corner) * t
          crossings += 1
        }
        let point = from + (Vector3(Double(x), Double(y), Double(z)) + centre / crossings) * size
        let normal = Vector3(slope(point, Vector3(1, 0, 0)), slope(point, Vector3(0, 1, 0)), slope(point, Vector3(0, 0, 1))).normalized
        vertexOf[cell] = arrays.vertexCount
        arrays.positions += [point.x, point.y, point.z]
        arrays.normals += [normal.x, normal.y, normal.z]
        guard let garment = sculpture.garment?(point) else { continue }
        garments += [garment.x, garment.y, garment.z, garment.w]
      }
    }
  }

  for cell in field.indices where vertexOf[cell] >= 0 {
    for axis in 0..<3 {
      let isInside = field[cell] < 0
      if isInside == (field[cell + strides[axis]] < 0) { continue }
      let u = strides[(axis + 1) % 3]
      let v = strides[(axis + 2) % 3]
      let quad = [vertexOf[cell], vertexOf[cell - u], vertexOf[cell - u - v], vertexOf[cell - v]]
      if quad.contains(where: { $0 < 0 }) { continue }
      let turned = isInside ? quad : quad.reversed()
      arrays.indices += [turned[0], turned[1], turned[2], turned[0], turned[2], turned[3]]
    }
  }
  let geometry = arrays.geometry()
  return garments.isEmpty ? geometry : geometry.setAttribute("garment", VertexAttribute(garments, itemSize: 4))
}
