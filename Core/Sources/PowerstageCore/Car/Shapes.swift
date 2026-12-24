import Foundation

func spline(_ values: [Double], _ at: Double) -> Double {
  let index = min(values.count - 2, max(0, Int(floor(at))))
  let t = at - Double(index)
  let (b, c) = (values[index], values[index + 1])
  let a = index > 0 ? values[index - 1] : b
  let d = index + 2 < values.count ? values[index + 2] : c
  let bend = 2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)
  return b + 0.5 * t * (c - a + t * bend)
}

func smoothOutline(_ points: Outline, _ steps: Int) -> Outline {
  let wrapped = [points[points.count - 1]] + points + [points[0], points[1]]
  let (xs, ys) = (wrapped.map(\.x), wrapped.map(\.y))
  return (0..<points.count * steps).map { step in
    let at = 1 + Double(step) / Double(steps)
    return SIMD2(spline(xs, at), spline(ys, at))
  }
}

func range(_ from: Double, _ to: Double, _ steps: Int) -> [Double] {
  (0...steps).map { from + (to - from) * Double($0) / Double(steps) }
}

func createGrid(_ points: [[Vector3]]) -> Geometry {
  let columns = points[0].count
  var arrays = MeshArrays()
  for row in 0..<points.count - 1 {
    for column in 0..<columns - 1 {
      let corner = row * columns + column
      arrays.indices += [corner, corner + 1, corner + columns, corner + 1, corner + columns + 1, corner + columns]
    }
  }
  for point in points.joined() { arrays.positions += [point.x, point.y, point.z] }
  return arrays.geometry()
}

func createSidePanel(_ outline: Outline, x: Double, width: Double, bevel: Double) -> Geometry {
  let geometry = extrude(outline.map { SIMD2(-$0.x, $0.y) }, depth: width, steps: 1, bevelSize: bevel, bevelDepth: bevel, bevelOffset: -bevel)
  geometry.translate(0, 0, x - width / 2)
  return creaseNormals(geometry.rotateY(.pi / 2), 0.7)
}

func createFloorPanel(_ outline: Outline, y: Double, height: Double, bevel: Double) -> Geometry {
  let geometry = extrude(outline.map { SIMD2($0.x, -$0.y) }, depth: height, steps: 1, bevelSize: bevel, bevelDepth: bevel, bevelOffset: -bevel)
  geometry.translate(0, 0, y)
  return creaseNormals(geometry.rotateX(-.pi / 2), 0.7)
}

func createTube(_ path: [Vector3], _ radius: Double) -> Geometry {
  let (xs, ys, zs) = (path.map(\.x), path.map(\.y), path.map(\.z))
  let steps = (path.count - 1) * 6
  let centres = (0...steps).map { step in
    let at = Double(step) / 6
    return Vector3(spline(xs, at), spline(ys, at), spline(zs, at))
  }
  return createGrid(centres.enumerated().map { step, centre in
    let along = (centres[min(steps, step + 1)] - centres[max(0, step - 1)]).normalized
    let side = along.cross(abs(along.y) < 0.9 ? Vector3(0, 1, 0) : Vector3(1, 0, 0)).normalized
    let over = along.cross(side)
    return (0..<11).map { turn in
      let angle = Double(turn) / 10 * .pi * 2
      return centre + side * (cos(angle) * radius) + over * (sin(angle) * radius)
    }
  })
}

func createRevolved(_ profile: Outline, _ sides: Int) -> Geometry {
  createGrid((0...sides).map { side in
    let angle = Double(side) / Double(sides) * .pi * 2
    return profile.map { Vector3($0.y, cos(angle) * $0.x, sin(angle) * $0.x) }
  })
}
