import simd

public enum ShaderVariant {
  // GLSL: herd.ts ANIMALS, paddock.ts VAN_PAINT, on sculpt.ts createPaintedMaterial
  public enum Painting { case cow, camel, reindeer, van }

  case standard
  // GLSL: ground.ts SNOW
  case snowGround(color: Texture, normal: Texture)
  // GLSL: ground.ts SAND
  case sandGround(color: Texture, normal: Texture)
  // GLSL: ground.ts TARMAC
  case tarmacGround(color: Texture, normal: Texture, grassColor: Texture, grassNormal: Texture)
  /// The tarmac shader with a loose road.
  case gravelGround(color: Texture, normal: Texture, grassColor: Texture, grassNormal: Texture)
  /// The tarmac shader with ploughed snow at the sides and what is left of it on the road.
  case frostGround(color: Texture, normal: Texture, grassColor: Texture, grassNormal: Texture)
  /// The tarmac shader in the mountains: the vertex colour holds snow, ice on the road and forest.
  case passGround(color: Texture, normal: Texture, grassColor: Texture, grassNormal: Texture)
  // GLSL: trees.ts (premultiplied map), birches.ts (straight map)
  case foliage(mipBoost: Float)
  // GLSL: car.ts, which throws the back faces away when seen from inside
  case paint(isSeenFromInside: Bool)
  // GLSL: car/cockpit.ts
  case cabin
  // GLSL: car/cockpit-display.ts
  case cockpitDisplay(DisplayReadout)
  // GLSL: ghost-car.ts GHOST_SHADER
  case ghost(GhostGlow)
  // GLSL: spectators.ts createClothing, TROUSERS, HATS and ZIP cold or warm
  case clothing(isWarm: Bool)
  // GLSL: spectators.ts flagMaterials
  case crowdFlag
  // GLSL: spectators.ts bannerMaterial
  case banner
  // GLSL: paddock.ts featherMaterial
  case feather
  // GLSL: smoke.ts
  case smoke
  case painted(Painting)
  // GLSL: boulders.ts frostedRock, vertex stage included
  case frostedRock(snowLine: Float)
  // GLSL: boulders.ts DESERT_ROCK
  case desertRock
  // GLSL: boulders.ts MOUNTAIN_ROCK
  case mountainRock
}

public final class StandardMaterial {
  public var name = ""
  public var color = Color(1, 1, 1)
  public var map: Texture?
  public var roughness: Float = 1
  public var roughnessMap: Texture?
  public var metalness: Float = 0
  public var normalMap: Texture?
  public var bumpMap: Texture?
  public var bumpScale: Float = 1
  public var emissive = Color(0, 0, 0)
  public var emissiveMap: Texture?
  public var emissiveIntensity: Float = 1
  /// At night: how strongly it throws the beams back, or in the cabin how brightly it is lit from behind.
  public var nightGlow: Float = 0
  public var clearcoat: Float = 0
  public var clearcoatRoughness: Float = 0
  public var opacity: Float = 1
  public var alphaTest: Float = 0
  public var isTransparent = false
  public var isDoubleSided = false
  public var isUnlit = false
  public var hasAlphaToCoverage = false
  public var hasVertexColors = false
  public var writesDepth = true
  public var polygonOffset: Float = 0
  public var variant = ShaderVariant.standard
  public var gpu: AnyObject?

  public init(_ configure: (StandardMaterial) -> Void = { _ in }) {
    configure(self)
  }

  init(copying source: StandardMaterial, _ configure: (StandardMaterial) -> Void) {
    (name, color, map, opacity, alphaTest) = (source.name, source.color, source.map, source.opacity, source.alphaTest)
    (roughness, roughnessMap, metalness) = (source.roughness, source.roughnessMap, source.metalness)
    (normalMap, bumpMap, bumpScale) = (source.normalMap, source.bumpMap, source.bumpScale)
    (emissive, emissiveMap, emissiveIntensity) = (source.emissive, source.emissiveMap, source.emissiveIntensity)
    (clearcoat, clearcoatRoughness, nightGlow) = (source.clearcoat, source.clearcoatRoughness, source.nightGlow)
    (isTransparent, isDoubleSided, isUnlit) = (source.isTransparent, source.isDoubleSided, source.isUnlit)
    (hasAlphaToCoverage, hasVertexColors, writesDepth) = (source.hasAlphaToCoverage, source.hasVertexColors, source.writesDepth)
    (polygonOffset, variant) = (source.polygonOffset, source.variant)
    configure(self)
  }
}

public final class PointsMaterial {
  public var sunDirection: SIMD3<Float>
  public var shade: Color
  public var sunlit: Color
  public var puff: Texture
  public var pixelScale: Float = 900
  /// From the world to a cube of -1 to 1 around the cabin, where nothing is drawn.
  public var toCabin = simd_float4x4(columns: (.zero, .zero, .zero, SIMD4(9, 9, 9, 1)))
  public var gpu: AnyObject?

  public init(sunDirection: SIMD3<Float>, shade: Color, sunlit: Color, puff: Texture) {
    self.sunDirection = sunDirection
    self.shade = shade
    self.sunlit = sunlit
    self.puff = puff
  }
}
