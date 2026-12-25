import Foundation

func buildImpreza(_ livery: Int) -> CarBody {
  let paint = createPaint(paintImprezaLivery(livery))
  let scoops = createImprezaScoops()
  let arches = IMPREZA_ARCHES.map { createImprezaArch(z: $0.z, y: $0.y, radius: $0.radius) }
  let shell = Mesh(mergeGeometries([IMPREZA_BODY.build(IMPREZA_SHEET), IMPREZA_GLASSHOUSE.build(IMPREZA_SHEET), scoops.skin, createImprezaWing(), createImprezaFogCovers(), createImprezaIntercooler()] + arches), paint)
  shell.castShadow = true
  let windows = Mesh(IMPREZA_GLASSHOUSE.buildGlass(), createGlassMaterial())
  let lamps = createImprezaLamps()
  let eye = Vector3(0.35, 1.14, -0.2)
  let inside = createImprezaInside(eye: eye)
  let cabin = ClassicCabin(body: IMPREZA_BODY, glasshouse: IMPREZA_GLASSHOUSE, eye: eye, floor: 0.27, dash: (0.945, 0.42))

  return CarBody(
    layout: CarLayout(size: (1.7, 4.34), bonnetCamera: [1.14, 0.85], headlamp: Vector3(0.57, 0.64, 2.02)),
    paint: paint, meshes: [shell, windows] + lamps.meshes + [lamps.glass] + createImprezaFittings(mouths: scoops.mouths) + inside, hiddenInside: [windows] + inside,
    brakeLight: lamps.brakeLight,
    wheels: WheelLook(
      rimRadius: 0.212, width: 0.212, spokes: 5,
      spoke: IMPREZA_SPOKE + mirror(IMPREZA_SPOKE).reversed(),
      spokeFace: (0.064, 0.028), dish: 0.012,
      barrel: [[0.222, 0.128], [0.228, 0.118], [0.214, 0.111], [0.206, 0.086], [0.202, 0.083], [0.191, 0.082], [0.187, 0.074], [0.187, 0.05], [0.198, 0.03], [0.196, -0.11], [0.222, -0.128]],
      hub: [[0, 0.098], [0.018, 0.097], [0.024, 0.092], [0.026, 0.05], [0.026, -0.05]],
      bolts: [(5, 0.046, 0.078, 0.008)], brake: (-0.008, 0.045),
      color: IMPREZA_LOOKS[livery].rim, roughness: 0.36, metalness: 0.45, caliper: 0x2a2c30, lettering: ["", ""]),
    cabin: Cabin(eye: eye, mirrors: SIDES.map { Vector3($0 * 0.905, 0.985, 0.512) }, mirrorSize: [0.165, 0.1], isClassic: true, cageColor: 0x44484e, buildTrim: cabin.buildTrim, buildCage: cabin.buildCage))
}
