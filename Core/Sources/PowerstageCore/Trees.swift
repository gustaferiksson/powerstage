import CoreGraphics
import Foundation

private struct Twig {
  let source: CGRect
  let stemX: Double
  let stemY: Double
}

private let TWIGS = [
  Twig(source: CGRect(x: 620, y: 805, width: 715, height: 785), stemX: 982, stemY: 1583),
  Twig(source: CGRect(x: 1310, y: 920, width: 655, height: 780), stemX: 1613, stemY: 1697),
  Twig(source: CGRect(x: 1330, y: 65, width: 595, height: 695), stemX: 1656, stemY: 752),
]
private let NEAR_DISTANCE = 62.0
private let DETAIL_DISTANCE = 80.0
private let SPARSE_DISTANCE = 230.0

func forestDensityAt(_ x: Double, _ z: Double) -> Double {
  noise(x / 85 + 40, z / 85) + 0.45 * noise(x / 24, z / 24) + 0.42
}

func randomFrom(_ seed: Int) -> () -> Double {
  var state = Int32(truncatingIfNeeded: seed)
  func shifted(_ value: Int32, _ bits: Int32) -> Int32 { Int32(bitPattern: UInt32(bitPattern: value) >> UInt32(bits)) }
  return {
    state = state &+ 0x6d2b79f5
    let a = (state ^ shifted(state, 15)) &* (1 | state)
    let b = (a &+ (a ^ shifted(a, 7)) &* (61 | a)) ^ a
    return Double(UInt32(bitPattern: b ^ shifted(b, 14))) / 4294967296
  }
}

private func paintBough(_ photo: CGImage, snowfall: Int) -> Texture {
  // Core Graphics converts a decoded webp again for every draw; a bitmap in the canvas's own format is drawn as it is.
  let sheet = Canvas(width: photo.width, height: photo.height)
  sheet.drawImage(photo, source: CGRect(x: 0, y: 0, width: photo.width, height: photo.height), in: CGRect(x: 0, y: 0, width: photo.width, height: photo.height))
  let twigs = sheet.image
  let canvas = Canvas(width: 1024, height: 1024)
  let random = randomFrom(4)

  canvas.strokeStyle = "#3a2c20"
  canvas.lineCap = .round
  for segment in 0..<20 {
    canvas.lineWidth = 15 - Double(segment) * 0.6
    canvas.beginPath()
    canvas.moveTo(512, 1020 - Double(segment) * 48)
    canvas.lineTo(512, 1020 - Double(segment + 1) * 48)
    canvas.stroke()
  }

  for step in 0..<34 {
    let along = Double(step) / 33
    let side = step % 2 == 0 ? 1.0 : -1.0
    let twig = TWIGS[step % TWIGS.count]
    let size = (1 - along) * 330 + 190
    let scale = size / twig.source.height
    canvas.save()
    canvas.translate(512, 960 - along * 760)
    canvas.rotate(side * (1.15 - along * 0.75 + (random() - 0.5) * 0.3))
    let target = CGRect(x: (twig.source.minX - twig.stemX) * scale, y: (twig.source.minY - twig.stemY) * scale, width: twig.source.width * scale, height: size)
    canvas.drawImage(twigs, source: twig.source, in: target)
    canvas.restore()
  }

  let snow = gradient([(0, "rgba(238,243,250,0.92)"), (0.6, "rgba(232,239,248,0.6)"), (1, "rgba(230,238,248,0)")])
  canvas.blendMode = .sourceAtop
  for _ in 0..<snowfall {
    let along = random()
    let spread = (1 - along) * 330 + 70
    let x = 512 + (random() + random() - 1) * spread
    let y = 960 - along * 860
    let radius = 14 + random() * 38
    let centre = CGPoint(x: x, y: y)
    canvas.fillStyle = .radial(snow, from: centre, startRadius: 0, to: centre, endRadius: radius)
    canvas.fillRect(x - radius, y - radius, radius * 2, radius * 2)
  }

  return Texture(canvas.image, TextureOptions(isSrgb: true, isPremultiplied: true, anisotropy: 4))
}

private func buildBoughs(_ shape: TreeShape, whorls: Int, boughsPerWhorl: Int, rows: Int, widen: Double) -> Geometry {
  let random = randomFrom(shape.seed)
  var arrays = MeshArrays()

  for whorl in 0..<whorls {
    let height = shape.crown + (0.99 - shape.crown) * (1 - pow(1 - Double(whorl) / Double(whorls - 1), 1.3))
    let taper = shape.crown > 0.1 ? 0.6 * pow((1 - height) / (1 - shape.crown), 0.35) : pow(1 - height, 0.8)
    let reach = (taper * shape.slenderness + 0.022) * (0.8 + random() * 0.4)
    let twist = random() * .pi * 2

    for bough in 0..<boughsPerWhorl {
      let angle = twist + (Double(bough) + random() * 0.5) / Double(boughsPerWhorl) * .pi * 2
      let length = reach * (0.75 + random() * 0.4)
      let outX = cos(angle)
      let outZ = sin(angle)
      let halfWidth = length * 0.4 * widen
      let base = arrays.vertexCount
      let lift = height * 0.75 - 0.12
      let boughHeight = height + (random() - 0.5) * 0.02

      for row in 0...rows {
        let along = Double(row) / Double(rows)
        for column in [-1.0, 0, 1] {
          let across = column * halfWidth
          let sag = along * lift * length - along * along * length * 0.62 - abs(column) * halfWidth * 0.5
          arrays.positions += [outX * along * length - outZ * across, boughHeight + sag, outZ * along * length + outX * across]
          let normal = Vector3(outX * 0.75 - outZ * column * 0.45, 0.7, outZ * 0.75 + outX * column * 0.45).normalized
          arrays.normals += [normal.x, normal.y, normal.z]
          arrays.uvs += [0.5 + column * 0.46, 0.03 + along * 0.95]
          let shade = (0.3 + 0.7 * along) * (0.75 + 0.25 * height)
          arrays.colors += [shade, shade, shade]
        }
      }
      for row in 0..<rows {
        for column in 0..<2 {
          let corner = base + row * 3 + column
          arrays.indices += [corner, corner + 3, corner + 1, corner + 1, corner + 3, corner + 4]
        }
      }
    }
  }
  return arrays.geometry()
}

struct TreeShape {
  let seed: Int
  let slenderness: Double
  /// The height of the lowest bough, as a share of the tree.
  let crown: Double
}

let FIRS = [
  TreeShape(seed: 11, slenderness: 0.17, crown: 0.04),
  TreeShape(seed: 23, slenderness: 0.21, crown: 0.04),
  TreeShape(seed: 37, slenderness: 0.14, crown: 0.04),
]
let PINES = [
  TreeShape(seed: 11, slenderness: 0.17, crown: 0.04),
  TreeShape(seed: 53, slenderness: 0.27, crown: 0.44),
  TreeShape(seed: 61, slenderness: 0.23, crown: 0.52),
]

struct Planting {
  let group: Node
  let colliders: [Collider]
  let setDistance: (Double) -> Void
}

protocol Plants {
  func createChunk(_ index: Int) -> Planting
}

final class Forest: Plants {
  private struct Species {
    let detailed: Geometry
    let simple: Geometry
    let sparse: Geometry
  }

  private let road: Road
  private let needles: StandardMaterial
  private let trunkMaterial: StandardMaterial
  private let trunk: Geometry
  private let species: [Species]
  private let hasBareTrunks: Bool
  private let nearTrees: Int
  private let farTrees: Int

  /// The counts are attempts per chunk; the clearings take their share.
  init(_ road: Road, snowfall: Int, foliage: Color, shapes: [TreeShape] = FIRS, nearTrees: Int = 230, farTrees: Int = 240) throws {
    (self.road, self.nearTrees, self.farTrees) = (road, nearTrees, farTrees)
    let hasBareTrunks = shapes.contains { $0.crown > 0.1 }
    self.hasBareTrunks = hasBareTrunks
    let painting = BackgroundTask { paintBough(try loadImage("fir-twig.webp"), snowfall: snowfall) }
    let bark = Texture(try loadImage("bark.jpg"), TextureOptions(isSrgb: true, isRepeating: true, repeats: SIMD2(1, 7)))
    species = concurrentMap(shapes.count) { kind in
      return Species(
        detailed: buildBoughs(shapes[kind], whorls: 30, boughsPerWhorl: 6, rows: 2, widen: 1),
        simple: buildBoughs(shapes[kind], whorls: 19, boughsPerWhorl: 5, rows: 1, widen: 1.45),
        sparse: buildBoughs(shapes[kind], whorls: 12, boughsPerWhorl: 4, rows: 1, widen: 2)
      )
    }
    let bough = try painting.value()
    needles = StandardMaterial {
      $0.map = bough
      $0.color = foliage
      $0.alphaTest = 0.5
      $0.hasAlphaToCoverage = true
      $0.isDoubleSided = true
      $0.hasVertexColors = true
      $0.roughness = 0.9
      $0.variant = .foliage(mipBoost: 0.32)
    }
    trunkMaterial = StandardMaterial {
      $0.map = bark
      $0.color = Color(hex: hasBareTrunks ? 0xc08a62 : 0x9a8f88)
    }
    trunk = createCylinder(top: 0.0008, bottom: 0.014, height: 0.94, sides: 7, isOpen: true).translate(0, 0.47, 0)
  }

  func createChunk(_ index: Int) -> Planting {
    let random = randomFrom(index * 7919 + 13)
    let startZ = Double(index) * CHUNK_LENGTH
    let start = road.at(startZ)
    let (originX, originZ) = (start.x, start.z)
    let group = Node()
    group.position = Vector3(originX, 0, originZ)
    var colliders: [Collider] = []
    var near: [[Matrix4]] = species.map { _ in [] }
    var far = near

    for attempt in 0..<nearTrees + farTrees {
      let isNear = attempt < nearTrees
      let side = random() < 0.5 ? -1.0 : 1.0
      let spread = random()
      let offset = side * (isNear ? 7.2 + spread * (NEAR_DISTANCE - 7.2) : NEAR_DISTANCE + spread * 270)
      let station = startZ + random() * CHUNK_LENGTH
      let kind = Int(random() * Double(species.count))
      let size = random()
      let spin = random() * .pi * 2
      let row = road.at(station)
      let (x, z) = road.ground == nil ? (row.x + offset * 1.25, station) : (row.x + offset * row.cos, row.z - offset * row.sin)
      let place = road.locate(x, z)
      // Between two legs of a mountain road each tree belongs to the nearest one.
      if road.ground != nil && Int(floor(place.row.station / CHUNK_LENGTH)) != index { continue }
      if place.distance < place.row.halfWidth + 3.5 || road.isOpenGround(place) { continue }
      if road.forestDensity(place, x, z) < random() * 0.6 { continue }

      let edge = smoothstep(7, 20, place.distance)
      let height = (3.2 + size * size * 5) * (1 - edge) + (8.5 + size * 11) * edge
      let girth = height * (0.9 + random() * 0.35)
      let lean = Quaternion(axis: Vector3(cos(spin * 3), 0, sin(spin * 3)), angle: random() * 0.05)
      let rotation = Quaternion(axis: Vector3(0, 1, 0), angle: spin).premultiplied(by: lean)
      let matrix = Matrix4(
        position: Vector3(x - originX, road.heightFrom(place, x, z, 1) - 0.25, z - originZ),
        rotation: rotation,
        scale: Vector3(girth, height, girth)
      )
      if isNear { near[kind].append(matrix) } else { far[hasBareTrunks ? 0 : kind].append(matrix) }
      if place.distance < 30 { colliders.append(Collider(x: x, z: z, radius: 0.12 + height * 0.012)) }
    }

    func plant(_ matrices: [Matrix4], _ geometry: Geometry, _ material: StandardMaterial) -> InstancedMesh {
      let colors = matrices.indices.map { Color(repeating: Float(0.8 + 0.35 * abs(sin(Double($0) * 12.9)))) }
      let mesh = InstancedMesh(geometry, material, matrices: matrices, colors: colors)
      mesh.receiveShadow = true
      group.add(mesh)
      return mesh
    }

    let (species, hasBareTrunks) = (self.species, self.hasBareTrunks)
    let nearBoughs = near.enumerated().map { plant($1, species[$0].simple, needles) }
    let nearTrunks = near.map { plant($0, trunk, trunkMaterial) }
    for (kind, matrices) in far.enumerated() { _ = plant(matrices, species[kind].sparse, needles) }

    return Planting(group: group, colliders: colliders) { distance in
      let isDetailed = distance < DETAIL_DISTANCE
      for (mesh, kind) in zip(nearBoughs, species) {
        mesh.geometry = isDetailed ? kind.detailed : distance < SPARSE_DISTANCE ? kind.simple : kind.sparse
        mesh.shadowGeometry = isDetailed ? kind.simple : kind.sparse
        mesh.castShadow = distance < 150
      }
      for mesh in nearTrunks {
        mesh.visible = isDetailed || hasBareTrunks && distance < SPARSE_DISTANCE
        mesh.castShadow = isDetailed
      }
    }
  }
}
