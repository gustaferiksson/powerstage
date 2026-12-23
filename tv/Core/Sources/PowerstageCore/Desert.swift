import CoreGraphics
import Foundation

private let UP = Vector3(0, 1, 0)
private let SHRUBS = 210
private let SHRUB_DISTANCE = 260.0
private let FRONDS = 20

private struct StripRow {
  let left: Vector3
  let right: Vector3
  let normal: Vector3
  let v: Double
}

extension MeshArrays {
  fileprivate mutating func addStrip(_ rows: [StripRow], from u0: Double, to u1: Double) {
    let base = vertexCount
    for (index, row) in rows.enumerated() {
      positions += [row.left.x, row.left.y, row.left.z, row.right.x, row.right.y, row.right.z]
      normals += [row.normal.x, row.normal.y, row.normal.z, row.normal.x, row.normal.y, row.normal.z]
      uvs += [u0, row.v, u1, row.v]
      if index == 0 { continue }
      let corner = base + index * 2
      indices += [corner - 2, corner - 1, corner, corner - 1, corner + 1, corner]
    }
  }
}

private func growShrub(_ canvas: Canvas, _ random: () -> Double, x: Double, y: Double, angle: Double, length: Double, width: Double) {
  let endX = x + sin(angle) * length
  let endY = y - cos(angle) * length
  let tone = 70 + random() * 45
  canvas.strokeStyle = "rgb(\(tone + 18),\(tone),\(tone * 0.66))"
  canvas.lineWidth = width
  canvas.beginPath()
  canvas.moveTo(x, y)
  canvas.quadraticCurveTo(x + sin(angle * 0.5) * length * 0.5, y - length * 0.4, endX, endY)
  canvas.stroke()
  if width > 1.6 {
    for _ in 0..<3 {
      growShrub(canvas, random, x: endX, y: endY, angle: angle + (random() - 0.5) * 1.5, length: length * (0.55 + random() * 0.3), width: width * 0.6)
    }
    return
  }
  for _ in 0..<7 {
    let green = 95 + random() * 60
    canvas.fillStyle = "rgb(\(green * 1.02),\(green),\(green * 0.56))"
    canvas.beginPath()
    canvas.ellipse(endX + (random() - 0.5) * 34, endY + (random() - 0.5) * 34, 3 + random() * 5, 2 + random() * 2.5, random() * 3)
    canvas.fill()
  }
}

private func paintShrub(_ canvas: Canvas) {
  let random = randomFrom(31)
  canvas.lineCap = .round
  for stem in 0..<17 {
    growShrub(canvas, random, x: 256 + (random() - 0.5) * 60, y: 508, angle: (Double(stem) / 16 - 0.5) * 2.3, length: 120 + random() * 70, width: 7)
  }
}

private func paintFrond(_ canvas: Canvas) {
  let random = randomFrom(12)
  canvas.lineCap = .round
  for leaflet in 0..<150 {
    let along = Double(leaflet) / 149
    let y = 1010 - along * 960
    let reach = 118 * sin(min(1, along * 2.2 + 0.18) * .pi * 0.5) * (1 - pow(along, 4) * 0.75)
    for side in [-1.0, 1] {
      let green = 66 + random() * 52
      let isDry = random() < 0.1
      canvas.strokeStyle = isDry ? "#9c8450" : "rgb(\(green * 0.86),\(green),\(green * 0.45))"
      canvas.lineWidth = 4 + random() * 2
      canvas.beginPath()
      canvas.moveTo(128, y)
      canvas.quadraticCurveTo(128 + side * reach * 0.55, y - 28, 128 + side * reach * (0.85 + random() * 0.15), y - 40 - random() * 26)
      canvas.stroke()
    }
  }
  canvas.strokeStyle = "#8f8a4e"
  canvas.lineWidth = 7
  canvas.beginPath()
  canvas.moveTo(128, 1024)
  canvas.lineTo(128, 40)
  canvas.stroke()
}

private func paintPalmBark(_ canvas: Canvas) {
  let random = randomFrom(8)
  canvas.fillStyle = "#7d6648"
  canvas.fillRect(0, 0, 256, 256)
  for row in 0..<8 {
    for scale in 0..<9 {
      let x = Double(scale * 32 + (row % 2) * 16 - 16)
      let y = Double(row * 32)
      let shade = 70 + random() * 45
      canvas.fillStyle = "rgb(\(shade * 1.25),\(shade),\(shade * 0.7))"
      canvas.beginPath()
      canvas.moveTo(x, y)
      canvas.lineTo(x + 30, y)
      canvas.lineTo(x + 15, y + 30)
      canvas.fill()
    }
  }
}

private func buildShrub() -> Geometry {
  var quads = MeshArrays()
  for blade in 0..<4 {
    let angle = Double(blade) / 4 * .pi + 0.3
    let across = Vector3(cos(angle), 0, sin(angle))
    let lean = Vector3(-sin(angle), 0, cos(angle)) * (0.12 * (blade % 2 == 0 ? 1 : -1))
    let rows = [0.0, 1].map { v in
      let centre = lean * v + Vector3(0, v * 0.85 - 0.04, 0)
      return StripRow(left: centre - across * 0.65, right: centre + across * 0.65, normal: UP, v: v)
    }
    quads.addStrip(rows, from: 0, to: 1)
  }
  return quads.geometry()
}

private func buildPalm(_ seed: Int) -> (trunk: Geometry, crown: Geometry) {
  let random = randomFrom(seed)
  let sway = Vector3(0.5 + random() * 0.8, 0, (random() - 0.5) * 0.8)
  let height = 6.4 + random() * 2
  func trunkAt(_ along: Double) -> Vector3 { sway * (along * along) + Vector3(0, along * height, 0) }

  var trunk = MeshArrays()
  let sides = 9
  for side in 0..<sides {
    let directions = [side + 1, side].map { turn -> Vector3 in
      let angle = Double(turn) / Double(sides) * .pi * 2
      return Vector3(cos(angle), 0, sin(angle))
    }
    let rows = (0..<11).map { step -> StripRow in
      let along = Double(step) / 10
      let radius = 0.15 + 0.1 * pow(1 - along, 6) + 0.02 * (1 - along)
      let centre = trunkAt(along) + Vector3(0, step == 0 ? -0.5 : 0, 0)
      return StripRow(left: centre + directions[0] * radius, right: centre + directions[1] * radius, normal: (directions[0] + directions[1]).normalized, v: along * 9)
    }
    trunk.addStrip(rows, from: Double(side) / 3, to: Double(side + 1) / 3)
  }

  var crown = MeshArrays()
  let top = trunkAt(1)
  for frond in 0..<FRONDS {
    let angle = Double(frond) * 2.4 + random() * 0.3
    let lift = 1.05 - Double(frond) / Double(FRONDS) * 1.5
    let reach = 2.5 + random() * 0.7
    let outward = Vector3(cos(angle), 0, sin(angle))
    let across = Vector3(-outward.z, 0, outward.x)
    let spine = (0..<7).map { step -> Vector3 in
      let along = Double(step) / 6
      return top + outward * (along * reach * cos(lift * 0.6)) + Vector3(0, along * reach * sin(lift) - along * along * 1.75, 0)
    }
    for side in [-1.0, 1] {
      let normal = (UP + across * (side * 0.4) + outward * 0.3).normalized
      let rows = spine.enumerated().map { step, centre -> StripRow in
        let edge = centre + across * (side * 0.42) + Vector3(0, -0.2, 0)
        return StripRow(left: side < 0 ? edge : centre, right: side < 0 ? centre : edge, normal: normal, v: Double(step) / 6)
      }
      crown.addStrip(rows, from: side < 0 ? 0 : 0.5, to: side < 0 ? 0.5 : 1)
    }
  }
  return (trunk.geometry(), crown.geometry())
}

final class Desert: Plants {
  private let road: Road
  private let shrubMaterial: StandardMaterial
  private let frondMaterial: StandardMaterial
  private let barkMaterial: StandardMaterial
  private let shrub = buildShrub()
  private let palms = [3, 14, 27].map(buildPalm)

  init(_ road: Road) {
    self.road = road
    let foliage = { (material: StandardMaterial) in
      material.alphaTest = 0.35
      material.hasAlphaToCoverage = true
      material.isDoubleSided = true
      material.roughness = 0.95
    }
    shrubMaterial = StandardMaterial {
      foliage($0)
      $0.map = paintTexture(width: 512, height: 512, isSrgb: true, paint: paintShrub)
    }
    frondMaterial = StandardMaterial {
      foliage($0)
      $0.map = paintTexture(width: 256, height: 1024, isSrgb: true, paint: paintFrond)
    }
    let bark = paintTexture(width: 256, height: 256, isSrgb: true, paint: paintPalmBark)
    barkMaterial = StandardMaterial {
      $0.map = bark
      $0.bumpMap = bark
      $0.bumpScale = 2
      $0.roughness = 0.95
    }
  }

  func createChunk(_ index: Int) -> Planting {
    let random = randomFrom(index * 7919 + 47)
    let startZ = Double(index) * CHUNK_LENGTH
    let originX = road.at(startZ).x
    let group = Node()
    group.position = Vector3(originX, 0, startZ)
    var colliders: [Collider] = []

    func stand(_ x: Double, _ z: Double, size: Double, clearance: Double, sink: Double) -> Matrix4? {
      let place = road.locate(x, z)
      if place.distance < place.row.halfWidth + clearance || road.isOpenGround(place) { return nil }
      let position = Vector3(x - originX, road.heightFrom(place, x, z, 1) - sink, z - startZ)
      let spin = Quaternion(axis: UP, angle: random() * .pi * 2)
      let height = size * (0.8 + random() * 0.4)
      return Matrix4(position: position, rotation: spin, scale: Vector3(size, height, size))
    }

    var shrubs: [Matrix4] = []
    for _ in 0..<SHRUBS {
      let side = random() < 0.5 ? -1.0 : 1.0
      let x = originX + side * (5 + pow(random(), 1.6) * 150)
      let z = startZ + random() * CHUNK_LENGTH
      if noise(x / 42 + 9, z / 42) + 0.5 * noise(x / 11, z / 11) < random() * 0.9 - 0.15 { continue }
      guard let matrix = stand(x, z, size: 0.5 + pow(random(), 2) * 1.5, clearance: 1.9, sink: 0.05) else { continue }
      shrubs.append(matrix)
    }

    var groves: [[Matrix4]] = palms.map { _ in [] }
    if random() < 0.34 {
      let side = random() < 0.5 ? -1.0 : 1.0
      let centreX = road.at(startZ + CHUNK_LENGTH / 2).x + side * (16 + random() * 34)
      let centreZ = startZ + random() * CHUNK_LENGTH
      let count = 2 + Int(random() * 7)
      for _ in 0..<count {
        let x = centreX + (random() - 0.5) * 20
        let z = centreZ + (random() - 0.5) * 20
        guard let matrix = stand(x, z, size: 0.75 + random() * 0.45, clearance: 4.3, sink: 0.1) else { continue }
        groves[Int(random() * Double(palms.count))].append(matrix)
        colliders.append(Collider(x: x, z: z, radius: 0.25))
      }
    }

    let shrubColors = shrubs.indices.map { instance -> Color in
      let tone = 0.75 + 0.45 * abs(sin(Double(instance) * 7.3))
      return Color(Float(tone * 1.08), Float(tone), Float(tone * 0.86))
    }
    let shrubMesh = InstancedMesh(shrub, shrubMaterial, matrices: shrubs, colors: shrubColors)
    let palmMeshes = groves.enumerated().flatMap { kind, matrices in
      [InstancedMesh(palms[kind].trunk, barkMaterial, matrices: matrices), InstancedMesh(palms[kind].crown, frondMaterial, matrices: matrices)]
    }
    let meshes = [shrubMesh] + palmMeshes
    for mesh in meshes {
      mesh.receiveShadow = true
      mesh.castShadow = true
    }
    group.add(meshes)

    return Planting(group: group, colliders: colliders) { distance in
      shrubMesh.visible = distance < SHRUB_DISTANCE
      for mesh in meshes { mesh.castShadow = distance < 150 }
    }
  }
}
