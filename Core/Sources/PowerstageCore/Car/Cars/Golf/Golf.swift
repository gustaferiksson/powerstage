import Foundation

let GOLF_SHEET = LiverySheet(front: 2.06, rear: -1.98, halfWidth: 0.9, bottom: 0.12, top: 1.44)
let GOLF_ARCHES = [(z: 1.2375, y: 0.325, radius: 0.345), (z: -1.2375, y: 0.325, radius: 0.345)]

let GOLF_BODY = Hull(
  bottom: [[-1.9, 0.3], [-1.6, 0.21], [1.6, 0.2], [1.95, 0.24]],
  top: [[-1.9, 0.915], [-1.5, 0.93], [0.3, 0.935], [0.86, 0.925], [1.5, 0.85], [1.86, 0.785], [1.95, 0.755]],
  crown: [[-1.9, 0.01], [0.6, 0.02], [0.95, 0.045], [1.6, 0.04], [1.95, 0.012]],
  width: [[-1.9, 0.785], [-1.3, 0.82], [0.9, 0.825], [1.5, 0.805], [1.95, 0.775]],
  section: [[0, 0.035], [0.12, 0.012], [0.4, 0.002], [0.66, 0], [0.685, 0.007], [1, 0.03]],
  nose: [[0.2, 1.88], [0.4, 1.93], [0.58, 1.95], [0.76, 1.93]],
  tail: [[0.3, -1.84], [0.5, -1.88], [0.78, -1.885], [0.93, -1.85]],
  bow: (0.045, 0.035), corner: (0.075, 0.08), edge: 0.022, opening: (-1.7...0.7, 0.92))

let GOLF_GLASSHOUSE = Hull(
  bottom: [[-1.9, 0.9], [-1.5, 0.92], [0.3, 0.925], [0.9, 0.915]],
  top: [[-1.86, 1.335], [-1.3, 1.36], [-0.3, 1.375], [0.4, 1.365], [0.86, 1.345]],
  crown: [[-1.86, 0.015], [-1.2, 0.035], [0, 0.04], [0.5, 0.035], [0.86, 0.015]],
  width: [[-1.85, 0.735], [-1.2, 0.775], [0.2, 0.785], [0.84, 0.735]],
  section: [[0, 0], [0.5, 0.07], [1, 0.165]],
  nose: [[0.92, 0.85], [1.14, 0.55], [1.37, 0.27]],
  tail: [[0.92, -1.835], [1.14, -1.68], [1.37, -1.47]],
  bow: (0.1, 0.05), corner: (0.06, 0.09), edge: 0.03)

func buildGolf(_ livery: Int) -> CarBody {
  let look = GOLF_LOOKS[livery]
  let paint = createPaint(paintGolfLivery(livery))
  let arches = GOLF_ARCHES.map { GOLF_BODY.arch(z: $0.z, y: $0.y, radius: $0.radius, out: 0.018, spread: 0.055, sheet: GOLF_SHEET) }
  let shell = Mesh(mergeGeometries([GOLF_BODY.build(GOLF_SHEET), GOLF_GLASSHOUSE.build(GOLF_SHEET)] + arches), paint)
  shell.castShadow = true
  let windows = Mesh(GOLF_GLASSHOUSE.buildGlass(), createGlassMaterial())
  let lamps = createGolfLamps()
  let eye = Vector3(0.35, 1.16, -0.2)
  let inside = createGolfInside(eye: eye)
  let cabin = ClassicCabin(body: GOLF_BODY, glasshouse: GOLF_GLASSHOUSE, eye: eye, floor: 0.27, dash: (0.93, 0.38))

  return CarBody(
    layout: CarLayout(size: (1.68, 3.98), bonnetCamera: [1.14, 0.75], headlamp: Vector3(0.55, 0.667, 1.95)),
    paint: paint, meshes: [shell, windows] + lamps.meshes + createGolfFittings(trim: look.trim) + inside, hiddenInside: [windows] + inside,
    brakeLight: lamps.brakeLight,
    wheels: WheelLook(
      rimRadius: 0.194, width: 0.205, spokes: 14,
      spoke: [[-0.014, 0.05], [0.014, 0.05], [0.0095, 0.13], [0.0125, 0.212], [-0.0125, 0.212], [-0.0095, 0.13]],
      spokeFace: (0.092, 0.022), dish: 0.034,
      barrel: [[0.222, 0.128], [0.228, 0.118], [0.216, 0.112], [0.206, 0.09], [0.2, 0.04], [0.196, -0.11], [0.222, -0.128]],
      hub: [[0, 0.09], [0.024, 0.089], [0.029, 0.083], [0.05, 0.081], [0.056, 0.072], [0.056, -0.05]],
      lip: (0xd4d8dc, 4), brake: (-0.006, 0.045),
      color: look.rim, roughness: 0.38, metalness: 0.25, caliper: 0x2a2c30, lettering: ["", ""]),
    cabin: Cabin(eye: eye, mirrors: SIDES.map { Vector3($0 * GOLF_MIRROR.x, GOLF_MIRROR.y, GOLF_MIRROR.z - 0.002) }, mirrorSize: [0.135, 0.083], isClassic: true, buildTrim: cabin.buildTrim, buildCage: cabin.buildCage))
}
