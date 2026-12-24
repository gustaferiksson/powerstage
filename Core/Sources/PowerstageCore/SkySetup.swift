import Foundation

private let SHADOW_RADIUS = 95.0
private let SHADOW_MAP_SIZE = 4096

public final class SkySetup {
  public let sky: Sky
  private let sunDirection: Vector3
  private let right: Vector3
  private let up: Vector3

  init(_ look: SkyLook) throws {
    let elevation = look.sunElevation * .pi / 180
    sunDirection = Vector3(cos(look.azimuth) * cos(elevation), sin(elevation), sin(look.azimuth) * cos(elevation))
    right = Vector3(0, 1, 0).cross(sunDirection).normalized
    up = sunDirection.cross(right)
    let direction = sunDirection
    let image = try look.night.map { paintNight($0, moon: direction) } ?? loadImage(look.image!)
    sky = Sky(
      panorama: Texture(image, TextureOptions(isSrgb: true, isRepeating: true)),
      rotation: Float(look.sunAzimuthInPanorama - look.azimuth),
      intensity: Float(look.intensity),
      ambient: look.ambient,
      fog: look.fog,
      sun: Sun(
        direction: SIMD3<Float>(sunDirection), color: look.sun, distance: 210,
        shadow: ShadowSettings(size: SHADOW_MAP_SIZE, radius: Float(SHADOW_RADIUS), far: 420, bias: -0.0004, normalBias: 0.05)
      ),
      lights: look.night == nil ? nil : CarLights()
    )
  }

  public func followShadows(_ focus: Vector3) {
    let texel = SHADOW_RADIUS * 2 / Double(sky.sun.shadow.size)
    let alongRight = jsRound(focus.dot(right) / texel) * texel
    let alongUp = jsRound(focus.dot(up) / texel) * texel
    sky.sun.target = SIMD3<Float>(sunDirection * focus.dot(sunDirection) + right * alongRight + up * alongUp)
  }
}
