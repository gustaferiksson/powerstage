import CoreGraphics
import Foundation

private let WIDTH = 8.2
private let DEPTH = 5.6
private let WALL = 2.75
private let RISE = 2.5
private let EAVE = 0.4
private let PITCH = atan(RISE / (DEPTH / 2))

private func paintBoards(_ canvas: Canvas) {
  let random = randomFrom(3)
  let board = 1024.0 / 12
  for column in 0..<12 {
    let x = Double(column) * board
    let tone = 0.86 + random() * 0.2
    canvas.fillStyle = "rgb(\(112 * tone),\(39 * tone),\(29 * tone))"
    canvas.fillRect(x, 0, board, 1024)
    for _ in 0..<90 {
      canvas.fillStyle = random() < 0.6 ? "rgba(50,14,10,0.13)" : "rgba(190,90,70,0.1)"
      canvas.fillRect(x + random() * board, random() * 1200 - 180, 1 + random() * 2, 100 + random() * 500)
    }
    canvas.fillStyle = "rgba(22,6,4,0.75)"
    canvas.fillRect(x + board * 0.66, 0, 4, 1024)
    canvas.fillRect(x + board - 4, 0, 4, 1024)
    canvas.fillStyle = "rgba(200,95,75,0.22)"
    canvas.fillRect(x + board * 0.66 + 4, 0, 3, 1024)
  }
}

private func paintBoardRelief(_ canvas: Canvas) {
  let board = 1024.0 / 12
  canvas.fillStyle = "#777"
  canvas.fillRect(0, 0, 1024, 1024)
  canvas.fillStyle = "#eee"
  for column in 0..<12 { canvas.fillRect(Double(column) * board + board * 0.66 + 2, 0, board * 0.34 - 4, 1024) }
}

private func paintPane(_ canvas: Canvas) {
  let glow = gradient([(0, "#ffc878"), (0.5, "#a8662c"), (1, "#2a1a10")])
  canvas.fillStyle = .radial(glow, from: CGPoint(x: 128, y: 150), startRadius: 10, to: CGPoint(x: 128, y: 130), endRadius: 190)
  canvas.fillRect(0, 0, 256, 256)
  for side in [0.0, 1] {
    for fold in 0..<6 {
      let x = side * 256 + (1 - side * 2) * Double(fold) * 9
      canvas.fillStyle = fold % 2 == 0 ? "rgba(236,220,196,0.8)" : "rgba(196,172,140,0.8)"
      canvas.fillRect(x - side * 9, 0, 9, 256)
    }
  }
  canvas.fillStyle = "#3a2413"
  canvas.fillRect(70, 226, 116, 14)
  let flame = gradient([(0, "#fffbe6"), (1, "rgba(255,214,130,0)")])
  for candle in -3...3 {
    let x = 128 + Double(candle) * 16
    let y = 168 + Double(abs(candle)) * 13
    let centre = CGPoint(x: x, y: y - 5)
    canvas.fillStyle = "#efe6d2"
    canvas.fillRect(x - 3, y, 6, 226 - y)
    canvas.fillStyle = .radial(flame, from: centre, startRadius: 1, to: centre, endRadius: 11)
    canvas.fillRect(x - 12, y - 17, 24, 24)
  }
}

private func paintMasonry(_ canvas: Canvas) {
  let random = randomFrom(8)
  canvas.fillStyle = "#8d8780"
  canvas.fillRect(0, 0, 512, 512)
  for course in 0..<13 {
    for brick in -1..<5 {
      let tone = 0.8 + random() * 0.35
      canvas.fillStyle = "rgb(\(122 * tone),\(74 * tone),\(60 * tone))"
      canvas.fillRect(Double(brick * 128 + (course % 2) * 64 + 4), Double(course) * 39.4 + 3, 120, 33)
    }
  }
}

private func box(_ width: Double, _ height: Double, _ depth: Double, _ x: Double, _ y: Double, _ z: Double) -> Geometry {
  createBox(width, height, depth).translate(x, y, z)
}

private func extrudeAlongRidge(_ shape: Outline, _ length: Double, steps: Int, bevel: Double) -> Geometry {
  extrude(shape, depth: length, steps: steps, bevelSize: bevel, bevelDepth: bevel, bevelOffset: -bevel)
    .translate(0, 0, -length / 2)
    .rotateY(.pi / 2)
}

private func drapeSnow() -> Geometry {
  let halfSpan = DEPTH / 2 + EAVE + 0.1
  var top: Outline = []
  var bottom: Outline = []
  for step in 0...36 {
    let across = Double(step) / 36 * 2 - 1
    let ridge = (across * across + 0.012).squareRoot()
    let surface = WALL + RISE - abs(across) * halfSpan * RISE / (DEPTH / 2) + 0.06
    let rounded = WALL + RISE - ridge * halfSpan * RISE / (DEPTH / 2) + 0.06
    bottom.append(SIMD2(across * halfSpan, surface))
    top.append(SIMD2(across * halfSpan, rounded + 0.12 + 0.46 * (1 - pow(abs(across), 9)).squareRoot()))
  }

  let geometry = extrudeAlongRidge(bottom + top.reversed(), WIDTH + 0.75, steps: 44, bevel: 0.1)
  let position = geometry.position
  for vertex in 0..<position.count {
    var point = position.vector(vertex)
    let (x, z) = (point.x, point.z)
    let droop = max(0, abs(z) - DEPTH / 2) * 0.35
    point.y += 0.09 * noise(x * 0.8, z * 0.8 + 3) + 0.03 * noise(x * 2.7, z * 2.7) - droop * (0.5 + 0.5 * noise(x * 1.1, 9))
    point.z += jsSign(z) * droop * 0.5 * noise(x * 1.3, 4)
    position.set(vertex, point)
  }
  return creaseNormals(geometry, 0.8)
}

private struct Window {
  let trim: [Geometry]
  let pane: Geometry
  let sill: Geometry

  init(_ x: Double, _ y: Double) {
    let front = DEPTH / 2
    trim = [
      box(1.24, 0.13, 0.07, x, y + 0.67, front + 0.03),
      box(1.24, 0.13, 0.09, x, y - 0.67, front + 0.04),
      box(0.13, 1.24, 0.07, x - 0.555, y, front + 0.03),
      box(0.13, 1.24, 0.07, x + 0.555, y, front + 0.03),
      box(0.06, 1.24, 0.05, x, y, front + 0.025),
      box(0.98, 0.045, 0.04, x, y + 0.24, front + 0.02),
    ]
    pane = createPlane(width: 1, height: 1.22).translate(x, y, front + 0.012)
    sill = box(1.22, 0.07, 0.13, x, y - 0.575, front + 0.075)
  }
}

private func buildGableTrim() -> [Geometry] {
  let slope = DEPTH / 2 / cos(PITCH) + EAVE / cos(PITCH) + 0.05
  return [-1.0, 1].flatMap { end in
    [-1.0, 1].map { side in
      createBox(0.05, 0.2, slope)
        .translate(0, 0, side * slope / 2)
        .rotateX(side * PITCH)
        .translate(end * (WIDTH / 2 + 0.4), WALL + RISE - 0.03, 0)
    }
  }
}

private func buildParts(_ grain: Texture, hasSnow: Bool) -> [(geometry: Geometry, material: StandardMaterial)] {
  let gable: Outline = [[-DEPTH / 2, 0], [DEPTH / 2, 0], [DEPTH / 2, WALL], [0, WALL + RISE], [-DEPTH / 2, WALL]]
  let roof = [-1.0, 1].map { side in
    let slope = (DEPTH / 2 + EAVE - 0.14) / cos(PITCH)
    return createBox(WIDTH + 0.7, 0.1, slope)
      .translate(0, 0, side * slope / 2)
      .rotateX(side * PITCH)
      .translate(0, WALL + RISE + 0.02, 0)
  }
  let gableWindows = [-1.0, 1].map { end in
    let window = Window(0, 1.5)
    for part in window.trim + [window.pane, window.sill] { part.translate(0, 0, WIDTH / 2 - DEPTH / 2).rotateY(end * .pi / 2) }
    return window
  }
  let windows = [Window(-2.6, 1.5), Window(2.6, 1.5)] + gableWindows
  let corners = [-1.0, 1].flatMap { x in
    [-1.0, 1].map { z in box(0.2, WALL - 0.1, 0.2, x * (WIDTH / 2 - 0.07), WALL / 2, z * (DEPTH / 2 - 0.07)) }
  }
  let doorFront = DEPTH / 2
  let doorFrame = [
    box(0.13, 2.15, 0.08, -0.56, 1.1, doorFront + 0.03),
    box(0.13, 2.15, 0.08, 0.56, 1.1, doorFront + 0.03),
    box(1.32, 0.15, 0.1, 0, 2.22, doorFront + 0.04),
  ]
  let door = [box(0.99, 2.12, 0.04, 0, 1.08, doorFront + 0.02)] + [0.45, 1.05, 1.65].map { box(0.7, 0.42, 0.03, 0, $0, doorFront + 0.045) }
  let chimneyRim: Outline = (0..<24).map { step in
    let angle = Double(step) / 12 * .pi
    return SIMD2(0.34 * cos(angle), 0.34 * sin(angle))
  }
  let chimneySnow = creaseNormals(extrude(chimneyRim, depth: 0.08, steps: 1, bevelSize: 0.06, bevelDepth: 0.12, bevelOffset: 0), 0.9)
    .rotateX(-.pi / 2)
    .translate(1.7, WALL + RISE + 1.12, -0.5)

  let boards = paintTexture(width: 1024, height: 1024, isSrgb: true, repeats: SIMD2(0.45, 0.3), paint: paintBoards)
  let relief = paintTexture(width: 1024, height: 1024, isSrgb: false, repeats: SIMD2(0.45, 0.3), paint: paintBoardRelief)
  let masonry = paintTexture(width: 512, height: 512, isSrgb: true, paint: paintMasonry)
  let paneTexture = paintTexture(width: 256, height: 256, isSrgb: true, paint: paintPane)

  func merge(_ parts: [Geometry]) -> Geometry { projectMetreUvs(mergeGeometries(parts)) }
  func plain(_ hex: Int, _ roughness: Float, bumpScale: Float? = nil) -> StandardMaterial {
    StandardMaterial {
      $0.color = Color(hex: hex)
      $0.roughness = roughness
      guard let bumpScale else { return }
      $0.bumpMap = grain
      $0.bumpScale = bumpScale
    }
  }

  return [
    (merge([extrudeAlongRidge(gable, WIDTH, steps: 1, bevel: 0)]), StandardMaterial {
      $0.map = boards
      $0.bumpMap = relief
      $0.bumpScale = 5
      $0.roughness = 0.92
    }),
    (merge(corners + doorFrame + buildGableTrim() + windows.flatMap(\.trim)), plain(0xdedbd2, 0.7, bumpScale: 0.6)),
    (merge((hasSnow ? [drapeSnow(), chimneySnow] : []) + windows.map(\.sill)), plain(0xe2e7ee, 0.9, bumpScale: 1.2)),
    (merge(roof), plain(0x2c2723, 0.9)),
    (merge(door), plain(0x25402f, 0.6)),
    (merge([box(0.62, 2.4, 0.62, 1.7, WALL + RISE - 0.1, -0.5)]), StandardMaterial {
      $0.map = masonry
      $0.bumpMap = masonry
      $0.bumpScale = 2
      $0.roughness = 0.95
    }),
    (merge([box(WIDTH + 0.06, 1.8, DEPTH + 0.06, 0, -0.84, 0)]), plain(0x77777a, 0.95, bumpScale: 2)),
    (mergeGeometries(windows.map(\.pane)), StandardMaterial {
      $0.map = paneTexture
      $0.emissiveMap = paneTexture
      $0.emissive = Color(hex: 0xffffff)
      $0.emissiveIntensity = 0.22
      $0.roughness = 0.08
    }),
  ]
}

final class Cottages {
  private struct Plot {
    let side: Double
    let z: Double
    let offset: Double
    let floor: Double
  }

  private let parts: [(geometry: Geometry, material: StandardMaterial)]
  private let yellowBoards: StandardMaterial

  init(_ grain: Texture, hasSnow: Bool) {
    parts = buildParts(grain, hasSnow: hasSnow)
    yellowBoards = StandardMaterial(copying: parts[0].material) { $0.color = Color(4, 18, 5.5) }
  }

  private func findPlot(_ site: Site) -> Plot? {
    let random = randomFrom(site.index * 6007 + 101)
    let isFarmland = site.road.farmlandAt(site.road.locate(site.originX, site.originZ + 20)) > 0.5
    if random() > (isFarmland ? 0.8 : 0.22) { return nil }
    for _ in 0..<14 {
      let side = random() < 0.5 ? -1.0 : 1.0
      let offset = side * (22 + random() * 21)
      let z = site.startZ + 8 + random() * 24
      let corners = [(0.0, 0.0), (-4.5, -3.5), (4.5, -3.5), (-4.5, 3.5), (4.5, 3.5)].map { (z: z + $0, offset: offset + $1) }
      if corners.contains(where: { site.forestDensity($0.z, $0.offset) > 0.05 }) { continue }
      let footprint = corners.map { site.placeAt($0.z, $0.offset) }
      if footprint.contains(where: { site.clearance($0) < 9.3 }) { continue }
      let heights = footprint.map(\.y)
      if heights.max()! - heights.min()! > 1.3 { continue }
      return Plot(side: side, z: z, offset: offset, floor: heights.reduce(0, +) / Double(heights.count))
    }
    return nil
  }

  func settle(_ site: Site, _ colliders: inout [Collider]) -> (cottage: Node, chimney: Vector3)? {
    let yellowPlot = site.road.yellowHouse.flatMap { house -> Plot? in
      let z = site.road.zAtArc(house.arc)
      if z < site.startZ || z >= site.endZ { return nil }
      return Plot(side: jsSign(house.offset), z: z, offset: house.offset, floor: site.placeAt(z, house.offset).y)
    }
    guard let plot = yellowPlot ?? findPlot(site) else { return nil }
    let cottage = Node()
    cottage.name = "cottage"
    cottage.position = site.placeAt(plot.z, plot.offset)
    cottage.position.y = plot.floor + 0.05
    cottage.rotation.y = site.road.at(plot.z).heading - plot.side * .pi / 2 + 0.3 * sin(Double(site.index) * 7.3)
    cottage.add(parts.enumerated().map { Mesh($1.geometry, $0 == 0 && yellowPlot != nil ? yellowBoards : $1.material) })
    for along in [-2.4, 0, 2.4] {
      colliders.append(Collider(
        x: site.originX + cottage.position.x + cos(cottage.rotation.y) * along,
        z: site.originZ + cottage.position.z - sin(cottage.rotation.y) * along,
        radius: 2.9
      ))
    }
    let chimney = Vector3(1.7, WALL + RISE + 1.2, -0.5).rotated(around: Vector3(0, 1, 0), by: cottage.rotation.y) + cottage.position
    return (cottage, chimney)
  }
}
