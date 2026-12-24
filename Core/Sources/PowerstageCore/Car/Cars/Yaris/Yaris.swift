import Foundation

private let HUB_HEIGHT = 0.16
private let WHEELBASE_CENTRE = 0.29

func buildYaris() -> CarBody {
  let paint = createPaint(paintYarisLivery())
  let shell = Mesh(createYarisShell(), paint)
  shell.castShadow = true
  let windows = Mesh(createYarisGlass(), createGlassMaterial())
  let lamps = createYarisLamps()
  let fittings = createYarisFittings()

  return CarBody(
    layout: CarLayout(
      size: (1.8, 4.1),
      chassisOffset: Vector3(0, WHEEL_RADIUS - HUB_HEIGHT, -WHEELBASE_CENTRE)),
    paint: paint, meshes: [shell, windows] + lamps.meshes + fittings, hiddenInside: [windows, fittings[1], fittings[2]],
    brakeLight: lamps.brakeLight, wheels: WheelLook(),
    cabin: Cabin(mirrors: SIDES.map { Vector3($0 * 0.92, 0.862, 0.971) }, buildTrim: buildYarisTrim, buildCage: buildYarisCockpitCage))
}
