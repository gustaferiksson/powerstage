import Foundation

private let SEEDS = [5, 19, 42]
private let UP = Vector3(0, 1, 0)

private func paintBark(_ canvas: Canvas) {
  let random = randomFrom(9)
  canvas.fillStyle = "#d9d5cc"
  canvas.fillRect(0, 0, 512, 1024)
  for _ in 0..<500 {
    canvas.fillStyle = random() < 0.5 ? "rgba(150,140,128,0.12)" : "rgba(250,248,244,0.2)"
    canvas.fillRect(random() * 560 - 48, random() * 1024, 40 + random() * 160, 1 + random() * 12)
  }
  for _ in 0..<330 {
    let x = random() * 512
    let y = random() * 1024
    let width = 8 + pow(random(), 2) * 90
    canvas.fillStyle = "rgba(48,42,38,\(0.35 + random() * 0.5))"
    for wrap in [0.0, -512] {
      canvas.beginPath()
      canvas.ellipse(x + wrap, y, width / 2, 1 + random() * 2.6, 0)
      canvas.fill()
    }
  }
  canvas.fillStyle = "rgba(30,26,24,0.72)"
  for _ in 0..<9 {
    let x = 60 + random() * 390
    let y = 50 + random() * 920
    let width = 26 + random() * 50
    for layer in 0..<26 {
      let along = Double(layer) / 25 - 0.5
      let reach = width * (1 - abs(along) * 1.8) * (0.75 + random() * 0.5)
      canvas.fillRect(x - reach / 2 + (random() - 0.5) * 6, y + along * width * 0.9, reach, 2.5)
    }
  }
}

private struct PaintedTwig {
  let x: Double
  let y: Double
  let angle: Double
  let length: Double
  let width: Double
  let depth: Int
}

private func growTwig(_ canvas: Canvas, _ random: () -> Double, _ twig: PaintedTwig, hasLeaves: Bool) {
  let steps = 9
  let step = twig.length / Double(steps)
  var (x, y, angle) = (twig.x, twig.y, twig.angle)
  for segment in 0..<steps {
    angle += (random() - 0.5) * 0.22 - sin(angle) * 0.03
    let nextX = x + sin(angle) * step
    let nextY = y - cos(angle) * step
    let width = twig.width * (1 - Double(segment) / Double(steps) * 0.55)
    canvas.lineWidth = width
    canvas.strokeStyle = twig.depth == 0 ? "#2e211c" : "#38292a"
    canvas.beginPath()
    canvas.moveTo(x, y)
    canvas.lineTo(nextX, nextY)
    canvas.stroke()
    canvas.lineWidth = width * 0.45
    canvas.strokeStyle = "rgba(214,224,238,0.3)"
    canvas.beginPath()
    canvas.moveTo(x - width * 0.3, y - width * 0.2)
    canvas.lineTo(nextX - width * 0.3, nextY - width * 0.2)
    canvas.stroke()
    (x, y) = (nextX, nextY)
    for _ in 0..<(hasLeaves ? 2 : 0) {
      let tone = 0.7 + random() * 0.5
      canvas.fillStyle = "rgb(\(112 * tone),\(134 * tone),\(62 * tone))"
      canvas.beginPath()
      canvas.ellipse(x + (random() - 0.5) * 130, y + (random() - 0.5) * 130, 7 + random() * 5, 11 + random() * 7, random() * .pi)
      canvas.fill()
    }
    if twig.depth == 2 || segment == 0 { continue }
    let side = segment % 2 == 0 ? 1.0 : -1.0
    let reach = twig.length * (0.62 - Double(segment) * 0.045) * (0.7 + random() * 0.5)
    growTwig(canvas, random, PaintedTwig(x: x, y: y, angle: angle + side * (0.4 + random() * 0.4), length: reach, width: max(3.6, width * 0.62), depth: twig.depth + 1), hasLeaves: hasLeaves)
  }
}

private func paintTwigs(_ canvas: Canvas, hasLeaves: Bool) {
  canvas.lineCap = .round
  growTwig(canvas, randomFrom(31), PaintedTwig(x: 512, y: 1020, angle: 0, length: 900, width: 9, depth: 0), hasLeaves: hasLeaves)
}

extension MeshArrays {
  fileprivate mutating func sweep(_ points: [Vector3], radii: [Double], sides: Int, tone: (Int) -> Double) {
    let base = vertexCount
    var length = 0.0
    for (step, point) in points.enumerated() {
      let previous = points[max(0, step - 1)]
      let next = points[min(points.count - 1, step + 1)]
      let direction = (next - previous).normalized
      let across = direction.cross(Vector3(0.13, 0.05, 1)).normalized
      let over = across.cross(direction)
      length += point.distance(to: previous)
      let shade = tone(step)
      for side in 0...sides {
        let angle = Double(side) / Double(sides) * .pi * 2
        let normal = across * cos(angle) + over * sin(angle)
        let vertex = point + normal * radii[step]
        positions += [vertex.x, vertex.y, vertex.z]
        normals += [normal.x, normal.y, normal.z]
        uvs += [Double(side) / Double(sides), length / 1.5]
        colors += [shade, shade * 0.98, shade * 0.96]
      }
    }
    let ring = sides + 1
    for step in 0..<points.count - 1 {
      for side in 0..<sides {
        let a = base + step * ring + side
        indices += [a, a + 1, a + ring, a + 1, a + ring + 1, a + ring]
      }
    }
  }

  fileprivate mutating func hang(_ origin: Vector3, _ direction: Vector3, _ length: Double, roll: Double) {
    let base = vertexCount
    let side = direction.cross(Vector3(cos(roll), 0.2, sin(roll))).normalized
    for step in 0...2 {
      let along = Double(step) / 2
      var centre = origin + direction * (along * length)
      centre.y -= along * along * length * 0.42
      for edge in [-1.0, 1] {
        let corner = centre + side * (edge * length * 0.42)
        let normal = Vector3(corner.x, 1.2, corner.z).normalized
        positions += [corner.x, corner.y, corner.z]
        normals += [normal.x, normal.y, normal.z]
        uvs += [0.5 + edge * 0.5, along]
      }
    }
    indices += [0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4].map { base + $0 }
  }
}

private func growBirch(_ seed: Int) -> (trunk: Geometry, twigs: Geometry) {
  let random = randomFrom(seed)
  var bark = MeshArrays()
  var twigs = MeshArrays()

  let height = 9.5 + random() * 3.5
  let bendAngle = random() * .pi * 2
  let trunk = (0..<15).map { step -> Vector3 in
    let along = Double(step) / 14
    let bend = 0.7 * along * along + 0.1 * sin(along * 9 + Double(seed))
    return Vector3(cos(bendAngle) * bend, along * height, sin(bendAngle) * bend)
  }
  func trunkRadius(_ along: Double) -> Double { 0.012 + 0.115 * pow(1 - along, 0.85) + 0.05 * exp(-along * 28) }
  bark.sweep(trunk, radii: trunk.indices.map { trunkRadius(Double($0) / 14) }, sides: 9) { step in
    step == 0 ? 0.35 : max(0.4, 1 - Double(max(0, step - 9)) * 0.12)
  }

  let limbs = 20
  for limb in 0..<limbs {
    let along = 0.24 + Double(limb) / Double(limbs) * 0.72
    let at = along * 14
    let origin = trunk[Int(at)].lerp(trunk[min(14, Int(at) + 1)], at - floor(at))
    let turn = Double(limb) * 2.4 + random() * 0.7
    let outward = Vector3(cos(turn), 0, sin(turn))
    let reach = (0.75 + random() * 0.5) * (1.1 + 2.2 * sin(min(1, (1 - along) * 1.5) * .pi * 0.5))
    let points = (0..<6).map { step -> Vector3 in
      let out = Double(step) / 5
      let wander = (random() - 0.5) * 0.16 * out
      return origin + outward * (out * reach * 0.62) + Vector3(wander, reach * (0.95 * out - 0.42 * out * out), -wander)
    }
    let thickness = trunkRadius(along) * 0.42
    bark.sweep(points, radii: points.indices.map { max(0.006, thickness * (1 - Double($0) / 5.6)) }, sides: 4) { 0.5 - Double($0) * 0.05 }

    for spray in 0..<14 {
      let position = 0.9 + Double(spray) / 13 * 4.1
      let joint = min(4, Int(position))
      let start = points[joint].lerp(points[joint + 1], position - Double(joint))
      let turned = outward.rotated(around: UP, by: (random() - 0.5) * 2.3)
      let direction = (turned + Vector3(0, 0.15 + random() * 0.7, 0)).normalized
      let length = (0.85 + random() * 0.75) * (0.6 + reach * 0.17)
      twigs.hang(start, direction, length, roll: random() * .pi)
    }
  }
  return (bark.geometry(), twigs.geometry())
}

final class Birches {
  private let barkMaterial: StandardMaterial
  private let twigMaterial: StandardMaterial
  private let variants = SEEDS.map(growBirch)

  private let commonness: Double

  init(hasLeaves: Bool) {
    commonness = hasLeaves ? 0.75 : 0.4
    let bark = paintTexture(width: 512, height: 1024, isSrgb: true, paint: paintBark)
    barkMaterial = StandardMaterial {
      $0.map = bark
      $0.bumpMap = bark
      $0.bumpScale = 1.5
      $0.hasVertexColors = true
      $0.roughness = 0.75
      $0.isDoubleSided = true
    }
    twigMaterial = StandardMaterial {
      $0.map = paintTexture(width: 1024, height: 1024, isSrgb: true) { paintTwigs($0, hasLeaves: hasLeaves) }
      $0.alphaTest = 0.4
      $0.hasAlphaToCoverage = true
      $0.isDoubleSided = true
      $0.roughness = 0.9
      $0.variant = .foliage(mipBoost: hasLeaves ? 0.1 : 0.36)
    }
  }

  func scatter(_ site: Site, _ colliders: inout [Collider]) -> [Node] {
    let random = randomFrom(site.index * 3407 + 29)
    if random() > commonness { return [] }

    let side = random() < 0.5 ? -1.0 : 1.0
    let spread = random()
    let centreOffset = 10 + spread * spread * 30
    let centreZ = site.startZ + 6 + random() * 28
    var matrices: [[Matrix4]] = SEEDS.map { _ in [] }
    let count = 3 + Int(random() * 5)
    for _ in 0..<count {
      let offset = side * min(45, max(8, centreOffset + (random() - 0.5) * 11))
      var position = site.placeAt(centreZ + (random() - 0.5) * 12, offset)
      if site.clearance(position) < 3.3 { continue }
      let size = 0.65 + random() * 0.5
      let lean = Quaternion(axis: Vector3(random() - 0.5, 0, random() - 0.5).normalized, angle: random() * 0.08)
      let rotation = Quaternion(axis: UP, angle: random() * .pi * 2).premultiplied(by: lean)
      position.y -= 0.15
      matrices[Int(random() * Double(SEEDS.count))].append(Matrix4(position: position, rotation: rotation, scale: Vector3(repeating: size)))
      colliders.append(Collider(x: position.x + site.originX, z: position.z + site.originZ, radius: 0.16 * size))
    }

    return zip(matrices, variants).flatMap { group, variant -> [Node] in
      if group.isEmpty { return [] }
      let trunks = InstancedMesh(variant.trunk, barkMaterial, matrices: group)
      trunks.name = "birches"
      return [trunks, InstancedMesh(variant.twigs, twigMaterial, matrices: group)]
    }
  }
}
