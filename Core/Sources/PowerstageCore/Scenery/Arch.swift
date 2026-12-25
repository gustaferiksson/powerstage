import Foundation

private let ARCH_Z = 34.0
private let HALF_SPAN = 5.0
private let CREST = 5.6
private let FOOT = -0.6
private let CORNER = 1.5
private let RADIUS = 0.56

private func paintArch(_ canvas: Canvas, _ label: String) {
  let (width, height) = (Double(canvas.width), Double(canvas.height))
  canvas.fillStyle = "#c4122c"
  canvas.fillRect(0, 0, width, height)
  canvas.fillStyle = "#f1f3f5"
  for edge in [0.335, 0.665] { canvas.fillRect(width * edge - 22, 0, 44, height) }
  canvas.fillStyle = "#14171c"
  canvas.fillRect(0, 0, width * 0.13, height)
  canvas.fillRect(width * 0.87, 0, width * 0.13, height)

  canvas.fillStyle = "#f7f8fa"
  for (y, angle) in [(0, 0), (height / 2, Double.pi), (height, 0)] {
    for (text, x, size) in [("POWERSTAGE", width / 2, 218.0), (label, width * 0.215, 200), (label, width * 0.785, 200)] {
      canvas.save()
      canvas.translate(x, y)
      canvas.rotate(angle)
      canvas.setFont(.avenirCondensedHeavyItalic, size)
      canvas.fillText(text, 0, 0)
      canvas.restore()
    }
  }
}

private func tracePath(_ points: Int) -> [Vector3] {
  let straight = HALF_SPAN - CORNER
  let shoulder = CREST - CORNER
  let bend = (0..<65).map { step -> Vector3 in
    let along = Double(step) / 64
    return Vector3(-HALF_SPAN + CORNER * along * along, CREST - CORNER * (1 - along) * (1 - along), 0)
  }
  let half = [Vector3(-HALF_SPAN, FOOT, 0)] + bend
  let corners = half + half.reversed().map { Vector3(-$0.x, $0.y, 0) }
  let lengths = zip(corners.dropFirst(), corners).map { $0.distance(to: $1) }
  let total = 2 * (shoulder - FOOT + straight) + 2 * lengths[1..<65].reduce(0, +)
  var segment = 0
  var passed = 0.0
  return (0..<points).map { point in
    let distance = Double(point) / Double(points - 1) * total
    while segment < lengths.count - 1 && passed + lengths[segment] < distance {
      passed += lengths[segment]
      segment += 1
    }
    return corners[segment].lerp(corners[segment + 1], min(1, (distance - passed) / lengths[segment]))
  }
}

private func inflate() -> Geometry {
  let geometry = createFlatTube(path: tracePath(261), radius: RADIUS, sides: 40)
  let (position, normal, uv) = (geometry.position, geometry.normal, geometry.uv)
  for vertex in 0..<position.count {
    let along = Double(uv.array[vertex * 2]) * 16
    let seam = abs(along - jsRound(along)) * 1.18
    let around = Double(uv.array[vertex * 2 + 1]) * .pi * 2
    let pinch = -0.05 * exp(-pow(seam / 0.05, 2))
    let wrinkle = 0.012 * sin(around * 19 + jsRound(along) * 2) * exp(-seam / 0.13)
    position.set(vertex, position.vector(vertex) + normal.vector(vertex) * (pinch + wrinkle))
  }
  geometry.computeVertexNormals()
  return geometry
}

final class Arch {
  private let start: StandardMaterial
  private let finish: StandardMaterial
  private let geometry = inflate()

  init(_ grain: Texture) {
    func printArch(_ label: String) -> StandardMaterial {
      StandardMaterial {
        $0.map = paintTexture(width: 4096, height: 832, isSrgb: true) { paintArch($0, label) }
        $0.roughness = 0.42
        $0.bumpMap = grain
        $0.bumpScale = 0.6
      }
    }
    let arches = concurrentMap(2) { printArch(["START", "FINISH"][$0]) }
    (start, finish) = (arches[0], arches[1])
  }

  func raise(_ site: Site) -> [Node] {
    let gates = [(z: ARCH_Z, material: start), (z: site.road.zAtArc(site.road.finishArc), material: finish)]
    guard let gate = gates.first(where: { $0.z >= site.startZ && $0.z < site.startZ + CHUNK_LENGTH }) else { return [] }
    let row = site.road.at(gate.z)
    let arch = Mesh(geometry, gate.material)
    arch.name = "arch"
    arch.position = Vector3(row.x - site.originX, row.elevation, row.z - site.originZ)
    arch.rotation.y = row.heading
    return [arch]
  }
}
