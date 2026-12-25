import Foundation

let ESCORT_SHEET = LiverySheet(front: 1.8, rear: -2.2, halfWidth: 0.9, bottom: 0.2, top: 1.42)
let ESCORT_ARCH = (y: 0.312, radius: 0.34, out: 0.852)
let ESCORT_AXLES = (front: 1.2, rear: -1.2)

let ESCORT_BODY = Hull(
  bottom: [[-2.12, 0.4], [-2.0, 0.395], [-1.8, 0.325], [-1.55, 0.3], [-1.0, 0.255], [0.85, 0.255], [1.5, 0.28]],
  top: [[-2.12, 0.862], [-2.0, 0.868], [-1.45, 0.915], [-0.6, 0.905], [0.58, 0.905], [0.9, 0.888], [1.5, 0.832], [1.68, 0.802], [1.757, 0.785]],
  crown: [[-2.12, 0.018], [-1.6, 0.035], [0.55, 0.045], [1.4, 0.04], [1.757, 0.014]],
  width: [[-2.12, 0.755], [-1.3, 0.78], [0, 0.785], [0.9, 0.775], [1.7, 0.735]],
  section: [[0, 0.04], [0.1, 0.014], [0.3, 0.003], [0.55, 0], [0.76, 0.012], [1, 0.05]],
  nose: [[0.28, 1.675], [0.45, 1.69], [0.475, 1.72], [0.56, 1.74], [0.77, 1.757], [0.82, 1.745]],
  tail: [[0.33, -1.96], [0.45, -2.08], [0.56, -2.105], [0.7, -2.125], [0.87, -2.11]],
  bow: (0.03, 0.03), corner: (0.045, 0.055), edge: 0.018, opening: (-1.53...0.42, 0.84))

let ESCORT_GLASSHOUSE = Hull(
  bottom: [[-1.62, 0.88], [0.58, 0.88]],
  top: [[-0.93, 1.316], [-0.7, 1.332], [-0.4, 1.34], [-0.15, 1.337], [0.05, 1.325]],
  crown: [[-0.93, 0.024], [-0.7, 0.037], [-0.4, 0.045], [-0.15, 0.041], [0.05, 0.028]],
  width: [[-1.62, 0.655], [-1.2, 0.695], [0, 0.706], [0.5, 0.68]],
  section: [[0, 0], [0.45, 0.055], [1, 0.15]],
  nose: [[0.93, 0.58], [1.33, 0.17]],
  tail: [[0.93, -1.62], [1.0, -1.49], [1.31, -1.06]],
  bow: (0.06, 0.05), corner: (0.05, 0.055), edge: 0.026)

func buildEscort(_ livery: Int) -> CarBody {
  let paint = createPaint(paintEscortLivery(livery))
  let arches = [ESCORT_AXLES.front, ESCORT_AXLES.rear].map(createEscortArch)
  let shell = Mesh(mergeGeometries([ESCORT_BODY.build(ESCORT_SHEET), ESCORT_GLASSHOUSE.build(ESCORT_SHEET), createEscortPaintedParts()] + arches), paint)
  shell.castShadow = true
  let windows = Mesh(ESCORT_GLASSHOUSE.buildGlass(), createGlassMaterial())
  let lamps = createEscortLamps()
  let eye = Vector3(0.34, 1.13, -0.44)
  let inside = createEscortInside(eye: eye)
  let cabin = ClassicCabin(body: ESCORT_BODY, glasshouse: ESCORT_GLASSHOUSE, eye: eye, floor: 0.27, dash: (0.91, 0.36))

  return CarBody(
    layout: CarLayout(size: (1.72, 3.96), bonnetCamera: [1.12, 0.5], headlamp: Vector3(0.553, 0.668, 1.77)),
    paint: paint, meshes: [shell, windows] + lamps.meshes + createEscortFittings() + inside, hiddenInside: [windows] + inside,
    brakeLight: lamps.brakeLight,
    wheels: WheelLook(
      rimRadius: 0.176, width: 0.232, spokes: 4,
      spoke: ESCORT_SPOKE + mirror(ESCORT_SPOKE).reversed(),
      spokeFace: (0.06, 0.028), dish: 0.03, ribs: [ESCORT_RIB, mirror(ESCORT_RIB).reversed()],
      barrel: [[0.222, 0.128], [0.228, 0.118], [0.215, 0.111], [0.206, 0.085], [0.203, 0.082], [0.189, 0.081], [0.185, 0.072], [0.186, 0.05], [0.198, 0.03], [0.196, -0.11], [0.222, -0.128]],
      hub: [[0, 0.076], [0.018, 0.074], [0.022, 0.06], [0.066, 0.058], [0.072, 0.048], [0.072, -0.05]],
      lip: (0xd9dde1, 4), bolts: [(4, 0.044, 0.062, 0.0095)], brake: (-0.008, 0.045),
      color: ESCORT_LOOKS[livery].rim, roughness: 0.36, metalness: 0.5, caliper: 0x24262a, lettering: ["", ""]),
    cabin: Cabin(eye: eye, mirrors: SIDES.map { Vector3($0 * ESCORT_MIRROR.x, ESCORT_MIRROR.y, ESCORT_MIRROR.z - 0.001) }, mirrorSize: [0.13, 0.076], isClassic: true, buildTrim: cabin.buildTrim, buildCage: cabin.buildCage))
}
