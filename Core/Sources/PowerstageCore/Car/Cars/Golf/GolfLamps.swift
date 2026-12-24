import Foundation

private let TAIL = (inner: 0.5, outer: 0.768, bottom: 0.592, height: 0.176)

private func paintTailLamp() -> (map: Texture, glow: Texture) {
  let size = (width: TAIL.outer - TAIL.inner, height: TAIL.height)
  let (lens, glow) = (createLampSheet(size.width, size.height, [0, 0]), createLampSheet(size.width, size.height, [0, 0]))
  lens.fill(box(0, 0, size.width, size.height), "#0a0b0d")
  glow.fill(box(0, 0, size.width, size.height), "#000")
  // From the inner end: reversing and fog lamp, then the indicator above the red lamp.
  let cells: [(Outline, String, String)] = [
    (box(0.008, 0.092, 0.088, 0.168), "#c9cdd1", "#000"), (box(0.008, 0.008, 0.088, 0.086), "#8f0a0c", "#101010"),
    (box(0.094, 0.092, 0.26, 0.168), "#d86a10", "#000"), (box(0.094, 0.008, 0.26, 0.086), "#b30d10", "#c8c8c8"),
  ]
  for (cell, color, light) in cells {
    lens.fill(cell, Canvas.Style(stringLiteral: color))
    glow.fill(cell, Canvas.Style(stringLiteral: light))
    for y in stride(from: cell[0].y, to: cell[2].y, by: 0.0095) { lens.stroke([[cell[0].x, y], [cell[1].x, y]], color: "rgba(0,0,0,0.28)", width: 0.002) }
  }
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image, TextureOptions(anisotropy: 4)))
}

private func buildTailLamps() -> Geometry {
  let (across, up) = (range(0, 1, 20), range(0, 1, 6))
  let rows = up.map { v in across.map { GOLF_BODY.rear(TAIL.outer - $0 * (TAIL.outer - TAIL.inner), TAIL.bottom + v * TAIL.height) } }
  return buildLens(rows, uv: up.map { v in across.map { SIMD2(1 - $0, v) } }, lift: 0.008)
}

func createGolfLamps() -> (meshes: [Mesh], brakeLight: StandardMaterial) {
  let (round, tail) = (paintRoundLamp(), paintTailLamp())
  let front = StandardMaterial {
    shineLikeGlass($0)
    $0.map = round.map
    $0.emissive = Color(hex: 0xfff1d6)
    $0.emissiveMap = round.glow
    $0.emissiveIntensity = 1.2
  }
  let brakeLight = StandardMaterial {
    shineLikeGlass($0)
    $0.map = tail.map
    $0.emissive = Color(hex: 0xff1408)
    $0.emissiveMap = tail.glow
  }
  let lamps = [(0.592, 0.088), (0.4, 0.066)].flatMap { x, radius in
    SIDES.map { side in
      let middle = GOLF_BODY.front(side * x, 0.667)
      return createRoundLens(radius: radius, bulge: 0.014).translate(middle.x, middle.y, middle.z + 0.012)
    }
  }
  return ([Mesh(mergeGeometries(lamps), front), Mesh(buildTailLamps(), brakeLight)], brakeLight)
}
