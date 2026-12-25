import Foundation

private let HALF_TENT = 2.1
private let EAVE = 2.25
private let BAND = 0.12
private let WINDSCREEN = SIMD2(0.651, 0.759)
private let BONNET = SIMD2(0.878, 0.479)
private let VAN_COLORS = [0xe8eaec, 0x8d949c, 0xc4122c, 0xd6d9dd]

private func vanDistance(_ signed: Vector3) -> Double {
  let (x, y, z) = (abs(signed.x), signed.y, signed.z)
  let outside = Vector3(x - 0.7 + 0.09 * max(0, y - 1.05), abs(y - 1.27) - 0.79, abs(z) - 2.33 + 0.05 * max(0, y - 1.2))
  let box = Vector3(max(0, outside.x), max(0, outside.y), max(0, outside.z)).length + min(0, outside.max()) - 0.28
  let windscreen = WINDSCREEN.x * (y - 1.3) + WINDSCREEN.y * (z - 2)
  let bonnet = BONNET.x * (y - 1.3) + BONNET.y * (z - 2)
  let slope = smoothUnion(windscreen, bonnet, 0.12)
  let body = -smoothUnion(-box, -slope, 0.1)
  let axle = min(hypot(y - 0.36, z - 1.62), hypot(y - 0.36, z + 1.55))
  let arched = max(body, -max(axle - 0.42, 0.68 - x))
  let wheel = max(axle - 0.36, abs(x - 0.82) - 0.12)
  let mirror = taperedCapsule(Vector3(x, y, z), Vector3(0.98, 1.42, 1.72), Vector3(1.13, 1.55, 1.7), 0.05, 0.09)
  return min(arched, wheel, mirror)
}

private func pitchTent() -> Geometry {
  let sides = [0.0, 1, 2, 3].flatMap { side -> [Geometry] in
    let slope = createPlane(width: 2, height: 1, columns: 10, rows: 12)
    slope.mapVectors(slope.position) { point in
      let rim = 0.5 - point.y
      return Vector3(point.x * rim * HALF_TENT, EAVE + 1.55 * pow(1 - rim, 1.55), rim * HALF_TENT)
    }
    slope.computeVertexNormals()
    let valance = createPlane(width: HALF_TENT * 2, height: 0.3, columns: 12).translate(0, EAVE - 0.15, HALF_TENT)
    for v in stride(from: 1, to: slope.uv.array.count, by: 2) { slope.uv.array[v] = Float(BAND + (1 - BAND) * Double(slope.uv.array[v])) }
    for v in stride(from: 1, to: valance.uv.array.count, by: 2) { valance.uv.array[v] = Float(Double(valance.uv.array[v]) * BAND) }
    return [slope, valance].map { $0.rotateY(side * .pi / 2) }
  }
  let wall = createPlane(width: HALF_TENT * 2 - 0.1, height: EAVE + 0.5, columns: 12, rows: 6).translate(0, EAVE / 2 - 0.25, 0.06 - HALF_TENT)
  let table = createBox(2.4, 0.74, 0.7).translate(0, 0.37, 0.9)
  for part in [wall, table] { fillUvs(part, BAND + 0.03) }
  return mergeGeometries(sides + [wall, table])
}

@discardableResult
func fillUvs(_ geometry: Geometry, _ value: Double) -> Geometry {
  geometry.setAttribute("uv", VertexAttribute([Float](repeating: Float(value), count: geometry.uv.array.count), itemSize: 2))
}

private func paintTent(_ canvas: Canvas) {
  let (width, height) = (Double(canvas.width), Double(canvas.height))
  let roof = height * (1 - BAND)
  canvas.fillStyle = "#c4122c"
  canvas.fillRect(0, 0, width, height)
  canvas.fillStyle = "#eceef0"
  canvas.fillRect(0, roof * 0.82, width, roof * 0.18)
  canvas.setFont(.avenirCondensedHeavyItalic, height * 0.085)
  canvas.fillText("POWERSTAGE", width / 2, height * (1 - BAND * 0.48))
}

private let FEATHER_ROWS = 24

private func cutFeather() -> Geometry {
  var arrays = MeshArrays()
  for row in 0...FEATHER_ROWS {
    let v = Double(row) / Double(FEATHER_ROWS)
    let tip = max(0, (v - 0.72) / 0.28)
    let bend = 0.72 * pow(tip, 2.2)
    for column in 0...6 {
      let u = Double(column) / 6
      arrays.positions += [bend + (0.74 - bend) * u, 0.75 + 2.95 * v + 0.35 * u * (1 - v) - 0.22 * u * tip * (1 - v), 0]
      arrays.uvs += [0.04 + u * 0.96, v]
      if row == FEATHER_ROWS || column == 6 { continue }
      let corner = row * 7 + column
      arrays.indices += [corner, corner + 1, corner + 7, corner + 1, corner + 8, corner + 7]
    }
  }
  let pole = createCylinder(top: 0.016, bottom: 0.022, height: 3.6, sides: 6).translate(-0.012, 1.15, 0)
  return mergeGeometries([arrays.geometry(), fillUvs(pole, 0.01)])
}

private func paintFeather(_ canvas: Canvas) {
  let (width, height) = (Double(canvas.width), Double(canvas.height))
  canvas.fillStyle = "#c4122c"
  canvas.fillRect(0, 0, width, height)
  canvas.fillStyle = "#14171c"
  canvas.fillRect(0, height * 0.84, width, height * 0.16)
  canvas.fillStyle = "#f1f3f5"
  canvas.fillRect(0, height * 0.82, width, height * 0.02)
  canvas.save()
  canvas.translate(width * 0.54, height * 0.47)
  canvas.rotate(-.pi / 2)
  canvas.setFont(.avenirCondensedHeavyItalic, 150)
  canvas.fillText("POWERSTAGE", 0, 0, maxWidth: height * 0.62)
  canvas.restore()
  canvas.fillStyle = "#15171a"
  canvas.fillRect(0, 0, width * 0.035, height)
}

final class Paddock {
  private let tent = pitchTent()
  private let frame: Geometry
  private let feather = cutFeather()
  private let van = sculpt(Sculpture(cell: 0.075, from: Vector3(-1.34, -0.12, -2.82), to: Vector3(1.34, 2.5, 2.86), distance: vanDistance))
  private let vanMaterial = StandardMaterial {
    $0.roughness = 0.55
    $0.variant = .painted(.van)
  }
  private let canvasMaterial: StandardMaterial
  private let steel = StandardMaterial {
    $0.color = Color(hex: 0x9aa0a6)
    $0.roughness = 0.45
    $0.metalness = 0.6
  }
  private let featherMaterial = StandardMaterial {
    $0.map = paintTexture(width: 256, height: 1024, isSrgb: true, paint: paintFeather)
    $0.isDoubleSided = true
    $0.roughness = 0.7
    $0.variant = .feather
  }

  init(_ grain: Texture) {
    let poles = [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)].map { x, z in
      createCylinder(top: 0.03, bottom: 0.03, height: EAVE + 0.8, sides: 8).translate(x * (HALF_TENT - 0.05), EAVE / 2 - 0.4, z * (HALF_TENT - 0.05))
    }
    frame = mergeGeometries(poles + [createBox(2.5, 0.04, 0.8).translate(0, 0.76, 0.9)])
    canvasMaterial = StandardMaterial {
      $0.map = paintTexture(width: 1024, height: 1024, isSrgb: true, paint: paintTent)
      $0.isDoubleSided = true
      $0.roughness = 0.75
      $0.bumpMap = grain
      $0.bumpScale = 0.3
    }
  }

  func pitch(_ site: Site, _ colliders: inout [Collider]) -> [InstancedMesh] {
    let road = site.road
    func placed(_ arc: Double, _ across: Double, _ lean: Double) -> Matrix4? {
      let z = road.zAtArc(arc)
      if z < site.startZ || z >= site.endZ { return nil }
      let row = road.at(z)
      return site.settleAt(z, across + jsSign(across) * row.halfWidth, row.heading + lean)
    }

    let rows = [-22, road.finishArc + 9]
    let tents = rows.flatMap { arc in
      [0, 5.2, 10.4].flatMap { step in [-1.0, 1].compactMap { side in placed(arc + step, side * 7.4, -side * Double.pi / 2) } }
    }
    let vanSpots = [(17.5, 7.6, 0.07), (24.5, 7.9, -0.05), (18.5, -7.8, Double.pi + 0.06), (3, -13.5, 0.4), (9, 13.6, 2.8)]
    let vans = rows.flatMap { arc in vanSpots.compactMap { step, across, lean in placed(arc + step, across, lean) } }
    let gates: [Double] = [27, 41, road.finishArc - 28, road.finishArc - 21] + road.jumps.flatMap { [$0.lip - 9, $0.lip - 3] }
    let feathers = gates.flatMap { arc in [-1.0, 1].compactMap { side in placed(arc, side * 1.9, side > 0 ? 0 : .pi) } }

    for (matrices, radius) in [(tents, 2.2), (vans, 1.5)] {
      colliders += matrices.map { Collider(x: $0.columns.3.x + site.originX, z: $0.columns.3.z + site.originZ, radius: radius) }
    }
    let vanColors = vans.indices.map { van -> Color in
      let choice = (van + site.index) % VAN_COLORS.count
      // The browser reads past the start of the list behind the start line, and gets black.
      return Color(hex: choice < 0 ? 0 : VAN_COLORS[choice])
    }
    return [
      InstancedMesh(tent, canvasMaterial, matrices: tents),
      InstancedMesh(frame, steel, matrices: tents),
      InstancedMesh(van, vanMaterial, matrices: vans, colors: vanColors),
      InstancedMesh(feather, featherMaterial, matrices: feathers),
    ]
  }
}
