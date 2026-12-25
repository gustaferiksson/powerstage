import PowerstageCore
import simd

// These mirror the structs of the same names in Shaders/, byte for byte.
struct FrameUniforms {
  var viewMatrix = matrix_identity_float4x4
  var projectionMatrix = matrix_identity_float4x4
  var shadowMatrix = matrix_identity_float4x4
  var unproject = matrix_identity_float4x4
  var pixelToView = SIMD4<Float>()
  var sunDirection = SIMD4<Float>()
  var sunWorldDirection = SIMD4<Float>()
  var sunColor = SIMD4<Float>()
  var ambientColor = SIMD4<Float>()
  var fogColor = SIMD4<Float>()
  var fogSunTint = SIMD4<Float>()
  var lightPosition: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) = (.zero, .zero, .zero, .zero, .zero, .zero)
  var lightColor: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) = (.zero, .zero, .zero, .zero, .zero, .zero)
  var fogDensity: Float = 0
  var environmentIntensity: Float = 1
  var shadowNormalBias: Float = 0
  var shadowBias: Float = 0
  var shadowTexel: Float = 0
  var panoramaRotation: Float = 0
  var pixelScale: Float = 900
  var time: Float = 0
  var lightCount: Int32 = 0
}

/// The lights of the car in view space, bound only for the shaders of the night.
struct NightUniforms {
  var left: SIMD4<Float>
  var right: SIMD4<Float>
  var forward: SIMD4<Float>
  var side: SIMD4<Float>
  var up: SIMD4<Float>
  /// The strength is the fourth component.
  var tail: SIMD4<Float>

  init(_ lights: CarLights, view: simd_float4x4) {
    left = view * SIMD4(lights.lamps[0], 1)
    right = view * SIMD4(lights.lamps[1], 1)
    forward = view * SIMD4(lights.forward, 0)
    side = view * SIMD4(lights.side, 0)
    up = view * SIMD4(lights.up, 0)
    tail = view * SIMD4(lights.tail, 1)
    tail.w = 0.25 + lights.braking * 1.75
  }
}

struct MaterialUniforms {
  var diffuse: SIMD4<Float>
  var emissive: SIMD4<Float>
  var uvRepeat: SIMD2<Float>
  var bumpRepeat: SIMD2<Float>
  var alphaTest: Float
  var roughness: Float
  var metalness: Float
  var clearcoat: Float
  var clearcoatRoughness: Float
  var bumpScale: Float
  var variant: SIMD4<Float>
}

struct DrawUniforms {
  var modelMatrix: simd_float4x4
  var receivesShadow: Float
}

struct InstanceData {
  var matrix: simd_float4x4
  var color: SIMD4<Float>
}

struct PointLook {
  var shade: SIMD4<Float>
  var sunlit: SIMD4<Float>
  var modelMatrix: simd_float4x4
  /// From view space.
  var toCabin: simd_float4x4
}

struct FilterStep {
  var face: simd_float3x3
  var roughness: Float
  var isDiffuse: Float
  var rotation: Float
}

struct Blur {
  var stride: SIMD2<Float>
  var count: Int32
  var centreWeight: Float
}

struct Film {
  var exposure: Float
  var speedBlur: Float
  var time: Float
  var aspect: Float
}
