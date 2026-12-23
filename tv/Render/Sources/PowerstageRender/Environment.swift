import Metal
import PowerstageCore
import simd

struct EnvironmentFilter {
  static let specularLevels = 6
  static let faces: [simd_float3x3] = [
    simd_float3x3([0, 0, -1], [0, -1, 0], [1, 0, 0]),
    simd_float3x3([0, 0, 1], [0, -1, 0], [-1, 0, 0]),
    simd_float3x3([1, 0, 0], [0, 0, 1], [0, 1, 0]),
    simd_float3x3([1, 0, 0], [0, 0, -1], [0, -1, 0]),
    simd_float3x3([1, 0, 0], [0, -1, 0], [0, 0, 1]),
    simd_float3x3([-1, 0, 0], [0, -1, 0], [0, 0, -1]),
  ]

  let shaders: ShaderLibrary
  let queue: MTLCommandQueue

  /// Level 0 mirrors the panorama, levels 1 to 5 are GGX by roughness and level 6 is diffuse.
  func filter(panorama: MTLTexture, rotation: Float, size: Int) throws -> MTLTexture {
    let pipeline = try shaders.pipeline("rgba16Float", file: "Environment.metal", vertex: "fullscreenVertex", fragment: "filterFragment") {
      $0.colorAttachments[0].pixelFormat = .rgba16Float
    }
    let descriptor = MTLTextureDescriptor.textureCubeDescriptor(pixelFormat: .rgba16Float, size: size, mipmapped: true)
    descriptor.mipmapLevelCount = Self.specularLevels + 1
    descriptor.storageMode = .private
    descriptor.usage = [.shaderRead, .renderTarget]
    guard let cube = shaders.device.makeTexture(descriptor: descriptor) else { throw RenderError(message: "No memory for the environment") }

    for level in 0...Self.specularLevels {
      for (side, face) in Self.faces.enumerated() {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = cube
        pass.colorAttachments[0].slice = side
        pass.colorAttachments[0].level = level
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        // One command buffer for each face keeps every submission far below the GPU watchdog.
        guard let commands = queue.makeCommandBuffer(), let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else {
          throw RenderError(message: "Could not filter the environment")
        }
        var step = FilterStep(
          face: face, roughness: min(1, Float(level) / Float(Self.specularLevels - 1)), isDiffuse: level == Self.specularLevels ? 1 : 0, rotation: rotation)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&step, length: MemoryLayout<FilterStep>.stride, index: 0)
        encoder.setFragmentTexture(panorama, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commands.commit()
      }
    }
    return cube
  }
}
