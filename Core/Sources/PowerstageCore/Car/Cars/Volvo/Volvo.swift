import Foundation

let VOLVO_SHEET = LiverySheet(front: 2.16, rear: -2.5, halfWidth: 0.9, bottom: 0.12, top: 1.46)
let VOLVO_ARCHES = [(z: 1.325, y: 0.33, radius: 0.36), (z: -1.325, y: 0.33, radius: 0.36)]

let VOLVO_BODY = Hull(
  bottom: [[-2.45, 0.36], [-2.1, 0.3], [-1.78, 0.222], [1.78, 0.212], [2.1, 0.25]],
  top: [[-2.45, 0.85], [-2.3, 0.872], [-1.6, 0.925], [0.3, 0.94], [0.9, 0.92], [1.6, 0.845], [2.1, 0.785]],
  crown: [[-2.45, 0.008], [-1.7, 0.02], [0.7, 0.022], [1, 0.03], [1.7, 0.024], [2.1, 0.008]],
  width: [[-2.45, 0.8], [-1.5, 0.832], [1.2, 0.835], [1.7, 0.822], [2.1, 0.8]],
  section: [[0, 0.03], [0.1, 0.008], [0.35, 0], [0.74, 0.002], [0.8, 0.01], [1, 0.045]],
  nose: [[0.25, 2.03], [0.42, 2.09], [0.56, 2.1], [0.77, 2.075]],
  tail: [[0.4, -2.37], [0.52, -2.43], [0.7, -2.445], [0.86, -2.435]],
  bow: (0.035, 0.03), corner: (0.05, 0.06), edge: 0.016, opening: (-1.6...0.77, 0.86))

let VOLVO_GLASSHOUSE = Hull(
  bottom: [[-1.7, 0.905], [-1.5, 0.915], [0.3, 0.925], [0.9, 0.905]],
  top: [[-1.7, 1.33], [-1.36, 1.342], [-1.15, 1.362], [-0.4, 1.38], [0.4, 1.365], [0.86, 1.35]],
  crown: [[-1.7, 0.02], [-1, 0.045], [0, 0.048], [0.5, 0.04], [0.86, 0.02]],
  width: [[-1.7, 0.735], [-1.2, 0.765], [0.2, 0.77], [0.84, 0.74]],
  section: [[0, 0], [0.5, 0.055], [1, 0.135]],
  nose: [[0.92, 0.88], [1.14, 0.665], [1.38, 0.43]],
  tail: [[0.92, -1.7], [1.2, -1.445], [1.29, -1.355], [1.335, -1.29], [1.38, -1.19]],
  bow: (0.1, 0.06), corner: (0.05, 0.07), edge: 0.024)

func buildVolvo(_ livery: Int) -> CarBody {
  let look = VOLVO_LOOKS[livery]
  let paint = createPaint(paintVolvoLivery(livery))
  let arches = VOLVO_ARCHES.map { VOLVO_BODY.arch(z: $0.z, y: $0.y, radius: $0.radius, out: 0.016, spread: 0.045, sheet: VOLVO_SHEET) }
  let shell = Mesh(mergeGeometries([VOLVO_BODY.build(VOLVO_SHEET), VOLVO_GLASSHOUSE.build(VOLVO_SHEET)] + arches), paint)
  shell.castShadow = true
  let windows = Mesh(VOLVO_GLASSHOUSE.buildGlass(), createGlassMaterial())
  let lamps = createVolvoLamps()
  let eye = Vector3(0.36, 1.17, -0.2)
  let inside = createVolvoInside(eye: eye, cage: livery == 0 ? 0x1d5fae : 0xb9bdc2)
  let cabin = ClassicCabin(body: VOLVO_BODY, glasshouse: VOLVO_GLASSHOUSE, eye: eye, floor: 0.28, dash: (0.955, 0.33))

  return CarBody(
    layout: CarLayout(size: (1.71, 4.79), bonnetCamera: [1.16, 0.8], headlamp: Vector3(0.46, 0.663, 2.08)),
    paint: paint, meshes: [shell, windows] + lamps.meshes + createVolvoFittings(trim: look.trim) + inside, hiddenInside: [windows] + inside,
    brakeLight: lamps.brakeLight,
    wheels: WheelLook(
      rimRadius: 0.208, width: 0.215, spokes: 20,
      spoke: [[-0.0045, 0.04], [0.0045, 0.04], [0.0045, 0.13], [0.0055, 0.19], [-0.0055, 0.19], [-0.0045, 0.13]],
      spokeFace: (0.074, 0.013), dish: 0.018, crossing: 0.21,
      barrel: [[0.222, 0.128], [0.228, 0.12], [0.217, 0.113], [0.194, 0.084], [0.185, 0.082], [0.184, 0.06], [0.184, -0.11], [0.222, -0.128]],
      hub: [[0, 0.079], [0.021, 0.078], [0.025, 0.072], [0.043, 0.07], [0.048, 0.06], [0.048, -0.05]],
      lip: (0xe4e7ea, 4), bolts: [(20, 0.1895, 0.083, 0.0032)], brake: (-0.004, 0.05),
      color: look.rim, roughness: 0.34, metalness: 0.55, caliper: 0x17181a, lettering: ["", ""]),
    cabin: Cabin(eye: eye, mirrors: SIDES.map { Vector3($0 * VOLVO_MIRROR.x, VOLVO_MIRROR.y, VOLVO_MIRROR.z - 0.002) }, mirrorSize: [0.158, 0.094], isClassic: true, cageColor: livery == 0 ? 0x153f76 : 0x9ba0a6, buildTrim: cabin.buildTrim, buildCage: cabin.buildCage))
}
