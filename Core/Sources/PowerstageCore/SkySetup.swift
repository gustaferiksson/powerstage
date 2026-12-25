import CoreGraphics
import Foundation

private let SHADOW_RADIUS = 95.0
private let SHADOW_MAP_SIZE = 4096

/// Shares of the picture's height: the sky above its mountains, and the horizon that it is stretched down to.
private let OPEN_SKY = (from: 0.436, to: 0.497)

/// The same clouds over flat land: a line of woods and lakeland hills instead of mountains.
private func overLowHills(_ photo: CGImage) -> CGImage {
  let canvas = Canvas(width: photo.width, height: photo.height)
  let (width, height) = (Double(photo.width), Double(photo.height))
  canvas.drawImage(photo, source: CGRect(x: 0, y: 0, width: width, height: height), in: CGRect(x: 0, y: 0, width: width, height: height))
  canvas.drawImage(photo, source: CGRect(x: 0, y: 0, width: width, height: height * OPEN_SKY.from), in: CGRect(x: 0, y: 0, width: width, height: height * OPEN_SKY.to))
  for (color, rise, seed) in [("#2f3d49", 0.0125, 3.0), ("#1c2a22", 0.0065, 11.0)] {
    canvas.fillStyle = Canvas.Style(stringLiteral: color)
    canvas.beginPath()
    canvas.moveTo(0, height * 0.52)
    for step in 0...1024 {
      let angle = Double(step) / 1024 * 2 * .pi
      let (east, north) = (cos(angle), sin(angle))
      let swell = 0.6 + 0.5 * noise(east * 5 + seed, north * 5) + 0.08 * noise(east * 60 + seed, north * 60)
      canvas.lineTo(Double(step) / 1024 * width, height * (0.5 - rise * swell))
    }
    canvas.lineTo(width, height * 0.52)
    canvas.fill()
  }
  return canvas.image
}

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
    let photo = try look.night.map { paintNight($0, moon: direction) } ?? loadImage(look.image!)
    let image = look.hasLowHills ? overLowHills(photo) : photo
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
