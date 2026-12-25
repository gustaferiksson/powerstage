func createGroundMaterial(_ stage: StageId, anisotropy: Int) throws -> StandardMaterial {
  func load(_ name: String) throws -> Texture {
    Texture(try loadImage("\(name).webp"), TextureOptions(isSrgb: name.hasSuffix("color"), isRepeating: true, anisotropy: anisotropy))
  }
  let variant: ShaderVariant = switch stage {
  case .snow, .vargasen: .snowGround(color: try load("snow-color"), normal: try load("snow-normal"))
  case .sand: .sandGround(color: try load("sand-color"), normal: try load("sand-normal"))
  case .tarmac: .tarmacGround(
    color: try load("asphalt-color"), normal: try load("asphalt-normal"),
    grassColor: try load("grass-color"), grassNormal: try load("grass-normal")
  )
  case .frost: .frostGround(
    color: try load("asphalt-color"), normal: try load("asphalt-normal"),
    grassColor: try load("grass-color"), grassNormal: try load("grass-normal")
  )
  case .turini: .passGround(
    color: try load("asphalt-color"), normal: try load("asphalt-normal"),
    grassColor: try load("grass-color"), grassNormal: try load("grass-normal")
  )
  case .ouninpohja, .pasture: .gravelGround(
    color: try load("asphalt-color"), normal: try load("asphalt-normal"),
    grassColor: try load("grass-color"), grassNormal: try load("grass-normal")
  )
  }
  return StandardMaterial {
    $0.roughness = 0.85
    $0.variant = variant
    $0.hasVertexColors = stage == .turini
  }
}
