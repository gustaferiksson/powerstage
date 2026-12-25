import Foundation

let QUATTRO_SHEET = LiverySheet(front: 2.2, rear: -2.65, halfWidth: 0.97, bottom: 0.1, top: 1.42)
let QUATTRO_ARCHES = [(z: 1.11, y: 0.335, radius: 0.365), (z: -1.11, y: 0.335, radius: 0.365)]

let QUATTRO_BODY = Hull(
  bottom: [[-1.85, 0.36], [-1.55, 0.27], [1.5, 0.25], [1.9, 0.27]],
  top: [[-1.85, 0.985], [-1.4, 0.985], [-0.6, 0.95], [0.3, 0.925], [0.7, 0.905], [1.1, 0.87], [1.6, 0.815], [1.92, 0.776]],
  crown: [[-1.85, 0.004], [-1.4, 0.012], [0.6, 0.022], [1.5, 0.02], [1.92, 0.006]],
  width: [[-1.84, 0.79], [-1.2, 0.81], [0.8, 0.815], [1.4, 0.81], [1.92, 0.8]],
  section: [[0, 0.03], [0.12, 0.01], [0.5, 0], [0.78, 0.004], [0.8, 0.01], [1, 0.03]],
  nose: [[0.25, 1.88], [0.56, 1.915], [0.776, 1.905]],
  tail: [[0.3, -1.78], [0.6, -1.84], [0.985, -1.815]],
  bow: (0.04, 0.03), corner: (0.045, 0.045), edge: 0.014, opening: (-1.36...0.5, 0.86))

let QUATTRO_GLASSHOUSE = Hull(
  bottom: [[-1.55, 0.977], [-0.6, 0.943], [0.3, 0.918], [0.75, 0.894]],
  top: [[-1.5, 1.268], [-0.8, 1.285], [-0.3, 1.298], [0.16, 1.29], [0.7, 1.262]],
  crown: [[-1.5, 0.012], [-0.8, 0.026], [-0.2, 0.034], [0.7, 0.018]],
  width: [[-1.5, 0.735], [-0.6, 0.782], [0.2, 0.788], [0.7, 0.752]],
  section: [[0, 0], [1, 0.15]],
  nose: [[0.9, 0.67], [1.3, 0.2]],
  tail: [[0.98, -1.5], [1.29, -0.8]],
  bow: (0.09, 0.03), corner: (0.05, 0.05), edge: 0.025)

func buildQuattro(_ livery: Int) -> CarBody {
  let look = QUATTRO_LOOKS[livery]
  let paint = createPaint(paintQuattroLivery(livery), metalness: look.metalness)
  let shell = Mesh(mergeGeometries([QUATTRO_BODY.build(QUATTRO_SHEET), QUATTRO_GLASSHOUSE.build(QUATTRO_SHEET)] + createQuattroPanels()), paint)
  shell.castShadow = true
  let windows = Mesh(QUATTRO_GLASSHOUSE.buildGlass(), createGlassMaterial())
  let lamps = createQuattroLamps()
  let eye = Vector3(0.35, 1.12, -0.38)
  let inside = createQuattroInside(eye: eye)
  let cabin = ClassicCabin(body: QUATTRO_BODY, glasshouse: QUATTRO_GLASSHOUSE, eye: eye, floor: 0.29, dash: (0.94, 0.38))

  return CarBody(
    layout: CarLayout(size: (1.86, 4.17), bonnetCamera: [1.14, 0.6], headlamp: Vector3(0.6, 0.677, 1.92)),
    paint: paint, meshes: [shell, windows] + lamps.meshes + createQuattroFittings(trim: look.trim) + inside, hiddenInside: [windows] + inside,
    brakeLight: lamps.brakeLight,
    wheels: WheelLook(
      rimRadius: 0.205, width: 0.245, spokes: 8,
      spoke: [[-0.03, 0.05], [0.03, 0.05], [0.034, 0.12], [0.04, 0.17], [0.056, 0.212], [-0.056, 0.212], [-0.04, 0.17], [-0.034, 0.12]],
      spokeFace: (0.09, 0.022), dish: 0.022,
      barrel: [[0.222, 0.128], [0.228, 0.118], [0.216, 0.112], [0.206, 0.088], [0.2, 0.04], [0.196, -0.11], [0.222, -0.128]],
      hub: [[0, 0.1], [0.026, 0.099], [0.032, 0.09], [0.062, 0.086], [0.068, 0.07], [0.068, -0.05]],
      lip: (0xc9cdd2, 3), bolts: [(count: 5, out: 0.046, x: 0.09, size: 0.007)], brake: (0.0, 0.05),
      color: look.rim, roughness: 0.42, metalness: 0.1, caliper: 0x2a2c30, lettering: ["TRELLBY", "TRELLBY"], letteringColor: "#e8e8e8"),
    cabin: Cabin(eye: eye, mirrors: SIDES.map { Vector3($0 * QUATTRO_MIRROR.x, QUATTRO_MIRROR.y, QUATTRO_MIRROR.z - 0.002) }, mirrorSize: [0.144, 0.092], isClassic: true, buildTrim: cabin.buildTrim, buildCage: cabin.buildCage))
}
