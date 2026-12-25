import Foundation

let DELTA_HEADLAMPS = [(x: 0.632, radius: 0.077), (x: 0.462, radius: 0.066)]
let DELTA_LAMP_HEIGHT = 0.671

private let TAIL = (inner: 0.61, bottom: 0.658, height: 0.262, width: 0.178)

private func paintTailLamp() -> (map: Texture, glow: Texture) {
  let (lens, glow) = (createLampSheet(TAIL.width, TAIL.height, [0, 0]), createLampSheet(TAIL.width, TAIL.height, [0, 0]))
  lens.fill(box(0, 0, TAIL.width, TAIL.height), "#16090a")
  glow.fill(box(0, 0, TAIL.width, TAIL.height), "#000")
  let cells: [(Outline, String, String)] = [
    (box(0.005, 0.184, 0.173, 0.257), "#a30c10", "#c8c8c8"),
    (box(0.005, 0.098, 0.173, 0.179), "#f59322", "#000"),
    (box(0.005, 0.005, 0.08, 0.093), "#c4262a", "#181818"),
    (box(0.085, 0.005, 0.173, 0.093), "#8c0a0d", "#707070"),
  ]
  for (cell, color, light) in cells {
    lens.fill(cell, Canvas.Style(stringLiteral: color))
    glow.fill(cell, Canvas.Style(stringLiteral: light))
    for y in stride(from: cell[0].y, to: cell[2].y, by: 0.011) { lens.stroke([[cell[0].x, y], [cell[1].x, y]], color: "rgba(0,0,0,0.25)", width: 0.002) }
  }
  return (Texture(lens.image, TextureOptions(isSrgb: true, anisotropy: 8)), Texture(glow.image, TextureOptions(anisotropy: 4)))
}

private func buildTailLamps() -> Geometry {
  let (across, up) = (range(0, 1, 28), range(0, 1, 8))
  let rows = up.map { v in across.map { DELTA_BODY.rear(TAIL.inner + (1 - $0) * TAIL.width, TAIL.bottom + v * TAIL.height) } }
  return buildLens(rows, uv: up.map { v in across.map { SIMD2(1 - $0, v) } }, lift: 0.01)
}

private func buildFogLamps() -> Geometry {
  mergeGeometries([(-0.6, -0.42), (0.42, 0.6)].map { from, to in
    let columns = range(from, to, 6)
    let rows = [0.322, 0.386].map { y in columns.map { deltaBumperFront($0, y) + Vector3(0, 0, 0.006) } }
    let uv = [0.3, 0.7].flatMap { v in range(0.2, 0.8, 6).flatMap { [Float($0), Float(v)] } }
    return createGrid(rows).setAttribute("uv", VertexAttribute(uv, itemSize: 2))
  })
}

func createDeltaLamps() -> (meshes: [Mesh], brakeLight: StandardMaterial) {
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
  let lamps = DELTA_HEADLAMPS.flatMap { x, radius in
    SIDES.map { side in
      let middle = DELTA_BODY.front(side * x, DELTA_LAMP_HEIGHT)
      return createRoundLens(radius: radius, bulge: 0.014).translate(middle.x, middle.y, middle.z - 0.014)
    }
  }
  return ([Mesh(mergeGeometries(lamps + [buildFogLamps()]), front), Mesh(buildTailLamps(), brakeLight)], brakeLight)
}
