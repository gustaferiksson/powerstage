import CoreGraphics
import Foundation
import ImageIO

public struct TextureOptions {
  public var isSrgb = false
  public var isRepeating = false
  public var isFlipped = true
  public var isPremultiplied = false
  public var anisotropy = 1
  public var repeats = SIMD2<Float>(1, 1)

  public init(isSrgb: Bool = false, isRepeating: Bool = false, isFlipped: Bool = true, isPremultiplied: Bool = false, anisotropy: Int = 1, repeats: SIMD2<Float> = SIMD2(1, 1)) {
    self.isSrgb = isSrgb
    self.isRepeating = isRepeating
    self.isFlipped = isFlipped
    self.isPremultiplied = isPremultiplied
    self.anisotropy = anisotropy
    self.repeats = repeats
  }
}

public struct TexturePixels {
  public let width: Int
  public let height: Int
  public let rgba: [UInt8]
}

public final class Texture {
  public let image: CGImage
  public let options: TextureOptions
  public var gpu: AnyObject?

  public init(_ image: CGImage, _ options: TextureOptions = TextureOptions()) {
    self.image = image
    self.options = options
  }

  // What the browser hands to WebGL: rows bottom first when flipped, straight alpha unless premultiplied.
  public func pixels() -> TexturePixels {
    let (width, height) = (image.width, image.height)
    let hasAlpha = ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
    var rgba = [UInt8](repeating: 0, count: width * height * 4)
    rgba.withUnsafeMutableBytes { bytes in
      let context = CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      )!
      context.setBlendMode(.copy)
      context.interpolationQuality = .none
      if options.isFlipped {
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
      }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      guard hasAlpha, !options.isPremultiplied else { return }
      let pixels = bytes.bindMemory(to: UInt8.self)
      for pixel in stride(from: 0, to: pixels.count, by: 4) {
        let alpha = Int(pixels[pixel + 3])
        if alpha == 255 || alpha == 0 { continue }
        for channel in pixel..<pixel + 3 { pixels[channel] = UInt8(min(255, (Int(pixels[channel]) * 255 + alpha / 2) / alpha)) }
      }
    }
    return TexturePixels(width: width, height: height, rgba: rgba)
  }
}

public struct AssetError: Error {
  public let message: String
}

public func assetURL(_ name: String) -> URL {
  Bundle.module.resourceURL!.appendingPathComponent("Assets/\(name)")
}

func decodeImage(_ data: Data, name: String) throws -> CGImage {
  guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    throw AssetError(message: "Cannot decode \(name)")
  }
  return image
}

public func loadImage(_ name: String) throws -> CGImage {
  try decodeImage(Data(contentsOf: assetURL(name)), name: name)
}
