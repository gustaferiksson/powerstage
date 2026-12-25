import Foundation
import Metal
import simd

private let bloomKernels = [6, 10, 14, 18, 22]

public struct FilmOptions {
  public var delta: Float
  public var speed: Float
  public var exposure: Float

  public init(delta: Float, speed: Float, exposure: Float) {
    (self.delta, self.speed, self.exposure) = (delta, speed, exposure)
  }
}

private struct Kernel {
  let centre: Float
  let single: [SIMD2<Float>]
  /// Two neighbouring texels in one bilinear sample. Exact only when the source has the size of the target.
  let paired: [SIMD2<Float>]

  init(size: Int) {
    let sigma = Float(size) / 3
    let weights = (0..<size).map { tap in 0.39894 * exp(-0.5 * Float(tap * tap) / (sigma * sigma)) / sigma }
    centre = weights[0]
    single = (1..<size).map { SIMD2(Float($0), weights[$0]) }
    paired = stride(from: 1, to: size, by: 2).map { tap in
      let next = tap + 1 < size ? weights[tap + 1] : 0
      let weight = weights[tap] + next
      return SIMD2(Float(tap) + next / weight, weight)
    }
  }
}

final class Post {
  static let sceneFormat = MTLPixelFormat.rgba16Float
  static let bloomFormat = MTLPixelFormat.rg11b10Float
  static let depthFormat = MTLPixelFormat.depth32Float
  static let samples = 4

  private struct Targets {
    let color: MTLTexture
    let depth: MTLTexture
    let resolved: MTLTexture
    let bright: MTLTexture
    let levels: [(across: MTLTexture, down: MTLTexture)]
  }

  private let device: MTLDevice
  private let brightPipeline: MTLRenderPipelineState
  private let blurPipeline: MTLRenderPipelineState
  private let filmPipeline: MTLRenderPipelineState
  private let kernels: [Kernel]
  private var targets: Targets?
  private var known: [Int: Targets] = [:]
  private var time: Float = 0

  init(shaders: ShaderLibrary, outputFormat: MTLPixelFormat) throws {
    device = shaders.device
    let makePipeline = { (fragment: String, format: MTLPixelFormat) in
      try shaders.pipeline("format \(format.rawValue)", file: "Post.metal", vertex: "fullscreenVertex", fragment: fragment) {
        $0.colorAttachments[0].pixelFormat = format
      }
    }
    brightPipeline = try makePipeline("brightFragment", Self.bloomFormat)
    blurPipeline = try makePipeline("blurFragment", Self.bloomFormat)
    filmPipeline = try makePipeline("filmFragment", outputFormat)
    kernels = bloomKernels.map(Kernel.init)
  }

  var size: (width: Int, height: Int) { targets.map { ($0.resolved.width, $0.resolved.height) } ?? (0, 0) }

  /// Keeps the targets of earlier sizes, so that going back and forth between a few sizes is free.
  func resize(width: Int, height: Int) throws {
    if let cached = known[height], cached.resolved.width == width {
      targets = cached
      return
    }
    let targets = try makeTargets(width: width, height: height)
    known[height] = targets
    self.targets = targets
  }

  private func makeTargets(width: Int, height: Int) throws -> Targets {
    let makeColor = { [device] (format: MTLPixelFormat, width: Int, height: Int) throws -> MTLTexture in
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, width), height: max(1, height), mipmapped: false)
      descriptor.storageMode = .private
      descriptor.usage = [.renderTarget, .shaderRead]
      guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError(message: "No memory for a \(width)x\(height) target") }
      return texture
    }
    let makeOnTile = { [device] (format: MTLPixelFormat) throws -> MTLTexture in
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
      descriptor.textureType = .type2DMultisample
      descriptor.sampleCount = Self.samples
      descriptor.storageMode = .memoryless
      descriptor.usage = .renderTarget
      guard let texture = device.makeTexture(descriptor: descriptor) else { throw RenderError(message: "No on-tile target") }
      return texture
    }
    let sizes = bloomKernels.indices.map { level in
      let scale = pow(2, Double(level + 1))
      return (Int((Double(width) / scale).rounded()), Int((Double(height) / scale).rounded()))
    }
    return try Targets(
      color: makeOnTile(Self.sceneFormat), depth: makeOnTile(Self.depthFormat),
      resolved: makeColor(Self.sceneFormat, width, height), bright: makeColor(Self.bloomFormat, sizes[0].0, sizes[0].1),
      levels: sizes.map { try (across: makeColor(Self.bloomFormat, $0.0, $0.1), down: makeColor(Self.bloomFormat, $0.0, $0.1)) })
  }

  var scenePass: MTLRenderPassDescriptor? {
    guard let targets else { return nil }
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = targets.color
    pass.colorAttachments[0].resolveTexture = targets.resolved
    pass.colorAttachments[0].loadAction = .dontCare
    pass.colorAttachments[0].storeAction = .multisampleResolve
    pass.depthAttachment.texture = targets.depth
    pass.depthAttachment.loadAction = .clear
    pass.depthAttachment.clearDepth = 1
    pass.depthAttachment.storeAction = .dontCare
    return pass
  }

  func encodeBloom(into commands: MTLCommandBuffer) {
    guard let targets else { return }
    draw(brightPipeline, sources: [targets.resolved], into: targets.bright, commands: commands) { _ in }
    for (level, (across, down)) in targets.levels.enumerated() {
      let source = level == 0 ? targets.bright : targets.levels[level - 1].down
      for (from, to, stride) in [(source, across, SIMD2<Float>(1 / Float(across.width), 0)), (across, down, SIMD2<Float>(0, 1 / Float(down.height)))] {
        let taps = from.width == to.width ? kernels[level].paired : kernels[level].single
        var blur = Blur(stride: stride, count: Int32(taps.count), centreWeight: kernels[level].centre)
        draw(blurPipeline, sources: [from], into: to, commands: commands) {
          $0.setFragmentBytes(&blur, length: MemoryLayout<Blur>.stride, index: 0)
          $0.setFragmentBytes(taps, length: taps.count * MemoryLayout<SIMD2<Float>>.stride, index: 1)
        }
      }
    }
  }

  func encodeFilm(into commands: MTLCommandBuffer, output: MTLTexture, options: FilmOptions) {
    guard let targets else { return }
    time = (time + options.delta * 61).truncatingRemainder(dividingBy: 100)
    var film = Film(
      exposure: options.exposure, speedBlur: min(0.035, max(0, options.speed - 14) * 0.0009), time: time,
      aspect: Float(output.width) / Float(output.height))
    draw(filmPipeline, sources: [targets.resolved] + targets.levels.map(\.down), into: output, commands: commands) {
      $0.setFragmentBytes(&film, length: MemoryLayout<Film>.stride, index: 0)
    }
  }

  private func draw(
    _ pipeline: MTLRenderPipelineState, sources: [MTLTexture], into target: MTLTexture, commands: MTLCommandBuffer,
    setUniforms: (MTLRenderCommandEncoder) -> Void
  ) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = .dontCare
    pass.colorAttachments[0].storeAction = .store
    guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
    encoder.setRenderPipelineState(pipeline)
    for (index, source) in sources.enumerated() { encoder.setFragmentTexture(source, index: index) }
    setUniforms(encoder)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }
}
