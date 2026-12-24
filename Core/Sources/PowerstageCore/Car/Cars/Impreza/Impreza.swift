import Foundation

func buildImpreza() -> CarBody {
  let paint = createPaint(paintImprezaLivery())
  let scoops = createImprezaScoops()
  let arches = IMPREZA_ARCHES.map { createImprezaArch(z: $0.z, y: $0.y, radius: $0.radius) }
  let shell = Mesh(mergeGeometries([IMPREZA_BODY.build(IMPREZA_SHEET), IMPREZA_GLASSHOUSE.build(IMPREZA_SHEET), scoops.skin, createImprezaWing(), createImprezaFogCovers(), createImprezaIntercooler()] + arches), paint)
  shell.castShadow = true
  let windows = Mesh(IMPREZA_GLASSHOUSE.buildGlass(), createGlassMaterial())
  let lamps = createImprezaLamps()
  let eye = Vector3(0.35, 1.14, -0.2)
  let inside = createImprezaInside(eye: eye)
  let cabin = ClassicCabin(body: IMPREZA_BODY, glasshouse: IMPREZA_GLASSHOUSE, eye: eye, floor: 0.27, dash: (0.89, 0.42))

  return CarBody(
    layout: CarLayout(size: (1.7, 4.34), bonnetCamera: [1.14, 0.85]),
    paint: paint, meshes: [shell, windows] + lamps.meshes + [lamps.glass] + createImprezaFittings(mouths: scoops.mouths) + inside, hiddenInside: [windows] + inside,
    brakeLight: lamps.brakeLight,
    wheels: WheelLook(
      rimRadius: 0.212, width: 0.212, spokes: 8,
      spoke: [[-0.021, 0.05], [0.021, 0.05], [0.0165, 0.11], [0.019, 0.17], [0.034, 0.212], [-0.034, 0.212], [-0.019, 0.17], [-0.0165, 0.11]],
      color: 0xc09a35, roughness: 0.36, metalness: 0.45, caliper: 0x2a2c30, lettering: ["", ""]),
    cabin: Cabin(eye: eye, mirrors: SIDES.map { Vector3($0 * 0.905, 0.985, 0.512) }, mirrorSize: [0.165, 0.1], isClassic: true, buildTrim: cabin.buildTrim, buildCage: cabin.buildCage))
}
