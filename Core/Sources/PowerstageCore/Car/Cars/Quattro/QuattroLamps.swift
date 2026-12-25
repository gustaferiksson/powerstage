import CoreGraphics
import Foundation

let QUATTRO_HEADLAMP = (inner: 0.435, bottom: 0.606, width: 0.315, height: 0.14)
let QUATTRO_RALLY_LAMP = (x: 0.565, y: 0.37, radius: 0.078)
/// The rally lamps stand upright, so they reach out of the sloping spoiler at the top.
let QUATTRO_LAMP_FACE = quattroSpoilerFront(QUATTRO_RALLY_LAMP.x, 0.3).z
private let TAIL = (inner: 0.44, bottom: 0.69, width: 0.325, height: 0.13)
/// The headlamp fills the upper part of its texture, the round rally lamp the lower left.
private let SHEET = (width: 0.315, height: 0.3, round: 0.075)

private func paintFront() -> (map: Texture, glow: Texture) {
  let (lens, glow) = (createLampSheet(SHEET.width, SHEET.height, [0, 0]), createLampSheet(SHEET.width, SHEET.height, [0, 0]))
  let low = SHEET.height - QUATTRO_HEADLAMP.height
  lens.fill(box(0, 0, SHEET.width, SHEET.height), "#0a0b0d")
  glow.fill(box(0, 0, SHEET.width, SHEET.height), "#000")
  for (from, to) in [(0.006, 0.153), (0.16, SHEET.width - 0.006)] {
    let (pane, middle) = (box(from, low + 0.006, to, SHEET.height - 0.006), CGPoint(x: (from + to) / 2, y: low + QUATTRO_HEADLAMP.height / 2))
    lens.fill(pane, blend(0, low, 0, SHEET.height, ["#4a535b", "#8b959d", "#b3bcc4", "#828c94", "#3a4249"]))
    lens.fill(circle([middle.x, middle.y], 0.058), .radial(gradient([(0, "#ffffff"), (0.18, "#e4eaef"), (0.3, "#59626a"), (0.6, "#838d95"), (0.9, "#d2d9df"), (1, "#394047")]), from: middle, startRadius: 0, to: middle, endRadius: 0.058))
    for x in stride(from: from + 0.01, to: to, by: 0.0118) { lens.stroke([[x, low + 0.006], [x, SHEET.height - 0.006]], color: "rgba(28,36,44,0.3)", width: 0.0016) }
    lens.stroke(pane + [pane[0]], color: "#d3d8dc", width: 0.003)
    glow.fill(pane, .radial(gradient([(0, "#c8ccd0"), (0.12, "#606366"), (0.35, "#222426"), (1, "#0a0b0b")]), from: middle, startRadius: 0, to: middle, endRadius: 0.12))
  }

  let (radius, centre) = (SHEET.round, CGPoint(x: SHEET.round, y: SHEET.round))
  lens.fill(circle([radius, radius], radius), .radial(gradient([(0, "#ffffff"), (0.14, "#f4ecd0"), (0.3, "#a09a82"), (0.7, "#8a8778"), (0.92, "#cfcab4"), (1, "#2a2c2e")]), from: centre, startRadius: 0, to: centre, endRadius: radius))
  for x in stride(from: 0.01, to: radius * 2, by: 0.0095) { lens.stroke([[x, 0], [x, radius * 2]], color: "rgba(40,38,28,0.26)", width: 0.0016) }
  glow.fill(circle([radius, radius], radius), .radial(gradient([(0, "#c8ccd0"), (0.14, "#6a6d70"), (0.35, "#222426"), (1, "#050505")]), from: centre, startRadius: 0, to: centre, endRadius: radius))
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image, TextureOptions(anisotropy: 4)))
}

private func paintTail() -> (map: Texture, glow: Texture) {
  let (lens, glow) = (createLampSheet(TAIL.width, TAIL.height, [0, 0]), createLampSheet(TAIL.width, TAIL.height, [0, 0]))
  lens.fill(box(0, 0, TAIL.width, TAIL.height), "#0c0a0b")
  glow.fill(box(0, 0, TAIL.width, TAIL.height), "#000")
  let (split, top) = (TAIL.height * 0.45, TAIL.height - 0.006)
  let cells: [(Outline, String, String)] = [
    (box(0.006, 0.006, 0.075, top), "#a30c10", "#c8c8c8"),
    (box(0.08, split + 0.003, 0.225, top), "#b80f14", "#d0d0d0"),
    (box(0.08, 0.006, 0.225, split - 0.003), "#d5d9dc", "#000"),
    (box(0.23, 0.006, TAIL.width - 0.006, top), "#e8780f", "#000"),
  ]
  for (cell, color, light) in cells {
    lens.fill(cell, Canvas.Style(stringLiteral: color))
    glow.fill(cell, Canvas.Style(stringLiteral: light))
    for y in stride(from: cell[0].y + 0.004, to: cell[2].y, by: 0.0095) { lens.stroke([[cell[0].x, y], [cell[1].x, y]], color: "rgba(0,0,0,0.24)", width: 0.002) }
  }
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image, TextureOptions(anisotropy: 4)))
}

private func buildHeadlamps() -> Geometry {
  let (across, up) = (range(0, 1, 20), range(0, 1, 6))
  let rows = up.map { v in across.map { QUATTRO_BODY.front(QUATTRO_HEADLAMP.inner + $0 * QUATTRO_HEADLAMP.width, QUATTRO_HEADLAMP.bottom + v * QUATTRO_HEADLAMP.height) } }
  let from = 1 - QUATTRO_HEADLAMP.height / SHEET.height
  return buildLens(rows, uv: up.map { v in across.map { SIMD2($0, from + v * (1 - from)) } }, lift: 0.009)
}

private func buildTailLamps() -> Geometry {
  let (across, up) = (range(1, 0, 20), range(0, 1, 6))
  let rows = up.map { v in across.map { QUATTRO_BODY.rear(TAIL.inner + $0 * TAIL.width, TAIL.bottom + v * TAIL.height) } }
  return buildLens(rows, uv: up.map { v in across.map { SIMD2($0, v) } }, lift: 0.01)
}

private func buildRallyLamps() -> Geometry {
  let share = SIMD2(SHEET.round * 2 / SHEET.width, SHEET.round * 2 / SHEET.height)
  let glass = createRoundLens(radius: QUATTRO_RALLY_LAMP.radius, bulge: 0.018)
  let uv = glass.uv.array.enumerated().map { $1 * Float($0 % 2 == 0 ? share.x : share.y) }
  glass.setAttribute("uv", VertexAttribute(uv, itemSize: 2))
  return mergeGeometries(SIDES.map { mergeGeometries([glass]).translate($0 * QUATTRO_RALLY_LAMP.x, QUATTRO_RALLY_LAMP.y, QUATTRO_LAMP_FACE) })
}

func createQuattroLamps() -> (meshes: [Mesh], brakeLight: StandardMaterial) {
  let (front, tail) = (paintFront(), paintTail())
  let headlamp = StandardMaterial {
    shineLikeGlass($0)
    $0.map = front.map
    $0.emissive = Color(hex: 0xfff1d6)
    $0.emissiveMap = front.glow
    $0.emissiveIntensity = 1.1
  }
  let brakeLight = StandardMaterial {
    shineLikeGlass($0)
    $0.map = tail.map
    $0.emissive = Color(hex: 0xff1408)
    $0.emissiveMap = tail.glow
  }
  return ([Mesh(mergeGeometries([buildHeadlamps(), buildRallyLamps()]), headlamp), Mesh(buildTailLamps(), brakeLight)], brakeLight)
}
