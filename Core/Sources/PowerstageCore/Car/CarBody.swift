import Foundation

/// Where the car stands, in metres from the point on the road midway between the axles: x to the left, y up, z forward.
/// Axles, track and wheel radius come from the CarSpec that the physics uses.
public struct CarLayout {
  /// Outside measures without the mirrors, for the shadow on the ground.
  let size: (width: Double, length: Double)
  /// The body can be drawn around another point. New cars leave this out and are drawn from the road up.
  var chassisOffset = Vector3()
  /// Height and distance ahead of the bonnet camera.
  public var bonnetCamera = SIMD2(1.2, 0.98)
  /// Middle of the left headlamp, where its beam starts at night. Without one it follows from the size.
  var headlamp: Vector3?
}

struct Cabin {
  /// The driver's eye, measured like the body. The steering wheel, levers and instruments follow it.
  var eye = DRIVER_EYE
  /// Middle of each mirror glass, left first.
  let mirrors: [Vector3]
  var mirrorSize = SIMD2(0.075, 0.1)
  /// Round dials and a round steering wheel in place of the screen and the flat one.
  var isClassic = false
  var trimColor = 0x303237
  var cageColor = 0x9ba0a6
  /// Dash, doors, pillars and headlining, only shown from the driver's seat.
  let buildTrim: () -> Geometry
  let buildCage: () -> Geometry
}

/// What each function in Cars/ returns.
struct CarBody {
  let layout: CarLayout
  let paint: StandardMaterial
  /// All of the body, the painted shell first and the windows second.
  let meshes: [Mesh]
  /// Those that the cockpit replaces: glass, cage and cabin.
  let hiddenInside: [Mesh]
  let brakeLight: StandardMaterial
  let wheels: WheelLook
  let cabin: Cabin
}

func createPaint(_ livery: Texture, metalness: Float = 0) -> StandardMaterial {
  StandardMaterial {
    $0.map = livery
    $0.roughness = 0.42
    $0.metalness = metalness
    $0.clearcoat = 0.6
    $0.clearcoatRoughness = 0.1
    $0.alphaTest = 0.5
    $0.hasAlphaToCoverage = true
    $0.isDoubleSided = true
    $0.variant = .paint(isSeenFromInside: false)
  }
}

func createGlassMaterial() -> StandardMaterial {
  StandardMaterial {
    $0.color = Color(hex: 0x07090b)
    $0.opacity = 0.62
    $0.roughness = 0.1
    $0.clearcoat = 1
    $0.clearcoatRoughness = 0
    $0.isTransparent = true
    $0.writesDepth = false
  }
}
