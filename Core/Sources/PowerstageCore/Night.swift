import CoreGraphics
import Foundation
import simd

/// Straight ahead for most of a stage, a little to the left.
private let MOON_AZIMUTH = 1.12
private let AIM = 0.028
private let (SKY_WIDTH, SKY_HEIGHT) = (1024, 512)
private let AURORA_STEPS = 36

/// The lamps of the player's car, in the world of the scene.
public struct CarLights {
  public var lamps = [SIMD3<Float>(), SIMD3<Float>()]
  public var tail = SIMD3<Float>()
  public var forward = SIMD3<Float>(0, 0, 1)
  public var side = SIMD3<Float>(1, 0, 0)
  public var up = SIMD3<Float>(0, 1, 0)
  public var braking: Float = 0

  init() {}

  init(_ pose: Matrix4, size: (width: Double, length: Double), headlamp: Vector3? = nil, isBraking: Bool) {
    let aim = pose * Matrix4(position: .zero, rotation: Quaternion(axis: Vector3(1, 0, 0), angle: AIM), scale: .one)
    let turn = aim.float
    func place(_ point: Vector3) -> SIMD3<Float> { SIMD3<Float>(point.applying(pose)) }
    let lamp = headlamp ?? Vector3(size.width * 0.36, 0.68, size.length * 0.48)
    lamps = [1.0, -1].map { place(Vector3($0 * lamp.x, lamp.y, lamp.z)) }
    tail = place(Vector3(0, 0.75, -size.length / 2 - 0.25))
    (side, up, forward) = (turn.columns.0.xyz, turn.columns.1.xyz, turn.columns.2.xyz)
    braking = isBraking ? 1 : 0
  }
}

extension SIMD4<Float> {
  fileprivate var xyz: SIMD3<Float> { SIMD3(x, y, z) }
}

struct NightLook {
  let zenith: Color
  let horizon: Color
  let ridge: (color: Color, height: Double, roughness: Double)
  let clouds: Double
  let aurora: Double
}

extension StageId {
  var nightSky: SkyLook {
    switch self {
    case .snow, .frost:
      moonlit(
        NightLook(zenith: Color(0.02, 0.036, 0.1), horizon: Color(0.075, 0.125, 0.23), ridge: (Color(0.028, 0.045, 0.085), 0.06, 7), clouds: 0, aurora: 1),
        elevation: 19, moon: Color(0.62, 0.86, 1.4), ambient: Color(0.045, 0.075, 0.15))
    case .sand:
      moonlit(
        NightLook(zenith: Color(0.026, 0.032, 0.095), horizon: Color(0.13, 0.115, 0.2), ridge: (Color(0.05, 0.043, 0.075), 0.045, 2), clouds: 0.12, aurora: 0),
        elevation: 21, moon: Color(1.35, 1.5, 1.95), ambient: Color(0.14, 0.15, 0.24))
    default:
      moonlit(
        NightLook(zenith: Color(0.02, 0.034, 0.09), horizon: Color(0.08, 0.12, 0.2), ridge: (Color(0.022, 0.034, 0.058), 0.13, 3), clouds: 0.5, aurora: 0),
        elevation: 21, moon: Color(1.4, 1.75, 2.5), ambient: Color(0.19, 0.26, 0.4))
    }
  }
}

private func moonlit(_ look: NightLook, elevation: Double, moon: Color, ambient: Color) -> SkyLook {
  SkyLook(
    image: nil, sunElevation: elevation, sunAzimuthInPanorama: MOON_AZIMUTH, intensity: 1, ambient: ambient, sun: moon,
    fog: Fog(color: look.horizon * 0.8, sunTint: Color(1.5, 1.45, 1.35), density: 0.0021), azimuth: MOON_AZIMUTH, night: look)
}

private func layered(_ x: Double, _ y: Double) -> Double {
  0.5 + noise(x, y) * 0.4 + noise(x * 2.1 + 7, y * 2.1 + 3) * 0.2 + noise(x * 4.3 + 1, y * 4.3 + 9) * 0.12
}

/// Curtains of light: where the view passes above a wavering line on the ground, lit from their lower edge upwards.
private func auroraAt(_ view: Vector3) -> Color {
  var sum = Color(0, 0, 0)
  for step in 0..<AURORA_STEPS {
    let rise = Double(step) / Double(AURORA_STEPS)
    let reach = (1 + rise * 0.9) / (view.y + 0.06)
    let (x, z) = (view.x * reach, view.z * reach)
    let sway = layered(x * 0.35 + 20, z * 0.35 + 4) * 5
    let line = abs(sin(z * 0.75 + sway + x * 0.22))
    let rays = 0.7 + 0.3 * noise(x * 5 + sway * 3, 40)
    let light = pow(1 - line, 6) * rays * smoothstep(0, 0.06, rise) * exp(-rise * 3.4)
    let hue = Color(0.12, 1, 0.42) * Float(1 - rise) + Color(0.3, 0.5, 0.8) * Float(rise)
    sum += hue * Float(light)
  }
  return sum * Float(5 / Double(AURORA_STEPS) * smoothstep(0.03, 0.2, view.y) * (1 - smoothstep(0.75, 0.98, view.y)))
}

private func nightColor(_ look: NightLook, _ view: Vector3, moon: Vector3) -> Color {
  let azimuth = atan2(view.z, view.x)
  let (east, north) = (cos(azimuth), sin(azimuth))
  let ridge = look.ridge.height * (0.25 + layered(east * look.ridge.roughness + 11, north * look.ridge.roughness + 5))
  let isLand = 1 - smoothstep(-0.006, 0.006, view.y - ridge)
  let nearMoon = max(0, view.dot(moon))
  let halo = Color(0.55, 0.72, 1) * Float(0.05 * pow(nearMoon, 6) + 0.16 * pow(nearMoon, 60) + 0.35 * pow(nearMoon, 900))
  let share = Float(pow(max(0, 1 - max(0, view.y)), 4))
  var sky = look.zenith * (1 - share) + look.horizon * share + halo

  if look.aurora > 0, view.y > 0.03 { sky += auroraAt(view) * Float(look.aurora) }
  if look.clouds > 0, view.y > 0.02 {
    let (x, z) = (view.x / (view.y + 0.12), view.z / (view.y + 0.12))
    let cover = Float(smoothstep(0.46, 0.75, layered(x * 1.1 + 3, z * 1.1)) * look.clouds * smoothstep(0.02, 0.12, view.y))
    let lit = look.horizon * 1.25 + halo * 1.6
    sky = sky * (1 - cover) + lit * cover
  }
  let land = look.ridge.color * (1 - share * 0.35) + look.horizon * (share * 0.35)
  return sky * Float(1 - isLand) + land * Float(isLand)
}

func paintNight(_ look: NightLook, moon: Vector3) -> CGImage {
  let rows = concurrentMap(SKY_HEIGHT) { row -> [UInt8] in
    let elevation = (0.5 - (Double(row) + 0.5) / Double(SKY_HEIGHT)) * .pi
    return (0..<SKY_WIDTH).flatMap { column -> [UInt8] in
      let azimuth = ((Double(column) + 0.5) / Double(SKY_WIDTH) - 0.5) * 2 * .pi
      let color = nightColor(look, Vector3(cos(azimuth) * cos(elevation), sin(elevation), sin(azimuth) * cos(elevation)), moon: moon)
      let bytes = [color.x, color.y, color.z].map { channel -> UInt8 in
        let value = min(1, max(0, Double(channel)))
        return UInt8(((value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055) * 255).rounded())
      }
      return bytes + [255]
    }
  }
  return imageFrom(rgba: Array(rows.joined()), width: SKY_WIDTH, height: SKY_HEIGHT)
}
