import Foundation
import Metal
import PowerstageCore
import simd

/// The preprocessor flags that writeStandardShader derives from a material in the browser version.
func shaderMacros(for material: StandardMaterial, layout: VertexLayout, isInstanced: Bool, isNight: Bool) -> [String] {
  var flags: [(String, Bool)] = [
    ("HAS_UV", layout.contains(.uv)),
    ("HAS_COLOR", layout.contains(.color)),
    ("USE_INSTANCING", isInstanced),
    ("USE_VERTEX_COLOR", material.hasVertexColors),
    ("USE_MAP", material.map != nil),
    ("USE_NORMAL_MAP", material.normalMap != nil),
    ("USE_ROUGHNESS_MAP", material.roughnessMap != nil),
    ("USE_BUMP_MAP", material.bumpMap != nil),
    ("USE_EMISSIVE_MAP", material.emissiveMap != nil),
    ("USE_CLEARCOAT", material.clearcoat > 0),
    ("USE_ALPHA_TEST", material.alphaTest > 0),
    ("USE_ALPHA_TO_COVERAGE", material.hasAlphaToCoverage),
    ("IS_DOUBLE_SIDED", material.isDoubleSided),
    ("IS_TRANSPARENT", material.isTransparent),
    ("IS_UNLIT", material.isUnlit),
    ("NIGHT", isNight),
  ]
  switch material.variant {
  case .standard: break
  case .snowGround: flags.append(("SNOW_GROUND", true))
  case .sandGround: flags.append(("SAND_GROUND", true))
  case .foliage: flags.append(("FOLIAGE", true))
  case .tarmacGround: flags.append(("TARMAC_GROUND", true))
  case .passGround: flags += [("TARMAC_GROUND", true), ("PASS", true)]
  case .frostGround: flags += [("TARMAC_GROUND", true), ("FROST", true)]
  case .gravelGround: flags += [("TARMAC_GROUND", true), ("GRAVEL", true)]
  case .paint: flags.append(("PAINT", true))
  case .cabin: flags.append(("CABIN", true))
  case .cockpitDisplay: flags.append(("COCKPIT_DISPLAY", true))
  case .ghost: flags.append(("GHOST", true))
  case .clothing(let isWarm): flags += [("CLOTHING", true), ("WARM", isWarm)]
  case .crowdFlag: flags.append(("CROWD_FLAG", true))
  case .banner: flags.append(("BANNER", true))
  case .feather: flags.append(("FEATHER", true))
  case .smoke: flags.append(("SMOKE", true))
  case .painted(let painting): flags += [("PAINTED", true), (String(describing: painting).uppercased(), true)]
  case .frostedRock: flags.append(("FROSTED_ROCK", true))
  case .desertRock: flags.append(("DESERT_ROCK", true))
  case .mountainRock: flags.append(("MOUNTAIN_ROCK", true))
  }
  return flags.filter(\.1).map(\.0)
}

/// Read every frame: the ghost, the display and the paint change while driving, and pipelines are cached by material.
func uniforms(for material: StandardMaterial) -> MaterialUniforms {
  let variant: SIMD4<Float> = switch material.variant {
  case .foliage(let mipBoost): SIMD4(mipBoost, 0, 0, 0)
  case .frostedRock(let snowLine): SIMD4(snowLine, 0, 0, 0)
  case .paint(let isSeenFromInside): SIMD4(isSeenFromInside ? 1 : 0, 0, 0, 0)
  case .ghost(let glow): SIMD4(glow.opacity, 0, 0, 0)
  case .cockpitDisplay(let readout): SIMD4(readout.gear, readout.speed, readout.revs, readout.lights)
  default: SIMD4()
  }
  return MaterialUniforms(
    diffuse: SIMD4(material.color, material.opacity), emissive: SIMD4(material.emissive * material.emissiveIntensity, material.nightGlow),
    uvRepeat: material.map?.options.repeats ?? SIMD2(1, 1), bumpRepeat: material.bumpMap?.options.repeats ?? SIMD2(1, 1),
    alphaTest: material.alphaTest, roughness: material.roughness, metalness: material.metalness, clearcoat: material.clearcoat,
    clearcoatRoughness: material.clearcoatRoughness, bumpScale: material.bumpScale, variant: variant)
}

/// The texture slots of standardFragment. Ground shares one sampler between its two textures.
func textureSlots(of material: StandardMaterial) -> [(slot: Int, texture: Texture)] {
  let maps = [material.map, material.normalMap, material.roughnessMap, material.bumpMap, material.emissiveMap]
  let own = maps.enumerated().compactMap { index, texture in texture.map { (slot: index + 2, texture: $0) } }
  switch material.variant {
  case .snowGround(let color, let normal), .sandGround(let color, let normal): return own + [(7, color), (8, normal)]
  case .tarmacGround(let color, let normal, let grassColor, let grassNormal), .gravelGround(let color, let normal, let grassColor, let grassNormal),
    .frostGround(let color, let normal, let grassColor, let grassNormal), .passGround(let color, let normal, let grassColor, let grassNormal):
    return own + [(7, color), (8, normal), (9, grassColor), (10, grassNormal)]
  default: return own
  }
}

final class GpuMaterial {
  enum Use: Int { case scene, shadow }

  let textures: [(slot: Int, entry: GpuTexture)]
  private var pipelines: [Int: MTLRenderPipelineState] = [:]
  private let lock = NSLock()

  init(textures: [(slot: Int, entry: GpuTexture)]) {
    self.textures = textures
  }

  func pipeline(layout: VertexLayout, isInstanced: Bool, isNight: Bool, use: Use, build: () throws -> MTLRenderPipelineState) rethrows -> MTLRenderPipelineState {
    let slot = layout.rawValue * 8 + (isNight ? 4 : 0) + use.rawValue * 2 + (isInstanced ? 1 : 0)
    lock.lock()
    defer { lock.unlock() }
    if let known = pipelines[slot] { return known }
    let pipeline = try build()
    pipelines[slot] = pipeline
    return pipeline
  }
}
