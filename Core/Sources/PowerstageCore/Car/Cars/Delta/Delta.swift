import Foundation

let DELTA_SHEET = LiverySheet(front: 2.02, rear: -1.98, halfWidth: 0.9, bottom: 0.1, top: 1.46)
let DELTA_ARCHES = [(z: 1.24, y: 0.32, radius: 0.345), (z: -1.24, y: 0.32, radius: 0.345)]

let DELTA_BODY = Hull(
  bottom: [[-1.85, 0.34], [-1.55, 0.25], [1.55, 0.24], [1.9, 0.27]],
  top: [[-1.8, 0.955], [-1.2, 0.945], [0.3, 0.905], [0.8, 0.885], [1.4, 0.83], [1.87, 0.772]],
  crown: [[-1.8, 0.005], [0.6, 0.02], [1.5, 0.018], [1.87, 0.006]],
  width: [[-1.82, 0.79], [-1.2, 0.805], [0.8, 0.81], [1.4, 0.8], [1.87, 0.785]],
  section: [[0, 0.035], [0.12, 0.012], [0.5, 0], [0.53, 0.006], [1, 0.035]],
  nose: [[0.25, 1.84], [0.57, 1.868], [0.77, 1.865]],
  tail: [[0.3, -1.8], [0.6, -1.84], [0.945, -1.82]],
  bow: (0.05, 0.035), corner: (0.045, 0.045), edge: 0.014, opening: (-1.65...0.7, 0.86))

let DELTA_GLASSHOUSE = Hull(
  bottom: [[-1.83, 0.945], [-1.2, 0.935], [0.3, 0.9], [0.9, 0.875]],
  top: [[-1.8, 1.32], [-1, 1.33], [-0.3, 1.34], [0.13, 1.33], [0.9, 1.305]],
  crown: [[-1.8, 0.015], [-1, 0.028], [0, 0.03], [0.9, 0.018]],
  width: [[-1.8, 0.765], [-1.2, 0.78], [0.2, 0.785], [0.9, 0.75]],
  section: [[0, 0], [1, 0.145]],
  nose: [[0.88, 0.87], [1.34, 0.28]],
  tail: [[0.945, -1.815], [1.33, -1.13]],
  bow: (0.1, 0.03), corner: (0.05, 0.05), edge: 0.025)

func buildDelta(_ livery: Int) -> CarBody {
  let look = DELTA_LOOKS[livery]
  let paint = createPaint(paintDeltaLivery(livery), metalness: look.metalness)
  let shell = Mesh(mergeGeometries([DELTA_BODY.build(DELTA_SHEET), DELTA_GLASSHOUSE.build(DELTA_SHEET)] + createDeltaPanels() + createDeltaBadges()), paint)
  shell.castShadow = true
  let windows = Mesh(DELTA_GLASSHOUSE.buildGlass(), createGlassMaterial())
  let lamps = createDeltaLamps()
  let eye = Vector3(0.35, 1.14, -0.2)
  let inside = createDeltaInside(eye: eye)
  let cabin = ClassicCabin(body: DELTA_BODY, glasshouse: DELTA_GLASSHOUSE, eye: eye, floor: 0.29, dash: (0.925, 0.38))

  return CarBody(
    layout: CarLayout(size: (1.7, 3.9), bonnetCamera: [1.14, 0.75], headlamp: Vector3(0.6, 0.671, 1.86)),
    paint: paint, meshes: [shell, windows] + lamps.meshes + createDeltaFittings(trim: look.trim) + inside, hiddenInside: [windows] + inside,
    brakeLight: lamps.brakeLight,
    wheels: WheelLook(
      rimRadius: 0.2, width: 0.225, spokes: 18,
      spoke: [[-0.011, 0.05], [0.011, 0.05], [0.0195, 0.11], [0.012, 0.126], [0.0115, 0.186], [0.034, 0.204], [0.035, 0.212], [-0.035, 0.212], [-0.034, 0.204], [-0.0115, 0.186], [-0.012, 0.126], [-0.0195, 0.11]],
      spokeFace: (0.084, 0.02), dish: 0.03,
      barrel: [[0.222, 0.128], [0.228, 0.118], [0.216, 0.112], [0.206, 0.088], [0.2, 0.04], [0.196, -0.11], [0.222, -0.128]],
      hub: [[0, 0.084], [0.022, 0.083], [0.027, 0.077], [0.05, 0.075], [0.056, 0.066], [0.056, -0.05]],
      lip: (0xd4d8dc, 4), brake: (-0.006, 0.045),
      color: look.rim, roughness: 0.42, metalness: 0.1, caliper: 0x2a2c30, lettering: ["", ""]),
    cabin: Cabin(eye: eye, mirrors: SIDES.map { Vector3($0 * DELTA_MIRROR.x, DELTA_MIRROR.y, DELTA_MIRROR.z - 0.002) }, mirrorSize: [0.144, 0.092], isClassic: true, buildTrim: cabin.buildTrim, buildCage: cabin.buildCage))
}
