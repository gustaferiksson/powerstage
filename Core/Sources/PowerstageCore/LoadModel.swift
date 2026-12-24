import Foundation

private struct TextureRef: Decodable { let index: Int }

private struct Gltf: Decodable {
  struct ModelNode: Decodable {
    let name: String
    let mesh: Int
    let translation: [Double]?
    let rotation: [Double]?
    let scale: [Double]?
    let matrix: [Double]?
    let skin: Int?
  }
  struct Primitive: Decodable {
    let attributes: [String: Int]
    let indices: Int
    let material: Int
  }
  struct ModelMesh: Decodable { let primitives: [Primitive] }
  struct Surface: Decodable {
    let baseColorFactor: [Float]?
    let baseColorTexture: TextureRef?
    let metallicRoughnessTexture: TextureRef?
    let roughnessFactor: Float?
    let metallicFactor: Float?
  }
  struct Clearcoat: Decodable {
    let clearcoatFactor: Float?
    let clearcoatRoughnessFactor: Float?
  }
  struct MaterialExtensions: Decodable { let KHR_materials_clearcoat: Clearcoat? }
  struct Material: Decodable {
    let name: String
    let alphaMode: String?
    let doubleSided: Bool?
    let normalTexture: TextureRef?
    let pbrMetallicRoughness: Surface
    let extensions: MaterialExtensions?
  }
  struct WebpSource: Decodable { let source: Int }
  struct TextureExtensions: Decodable { let EXT_texture_webp: WebpSource? }
  struct ModelTexture: Decodable {
    let source: Int?
    let extensions: TextureExtensions?
  }
  struct ModelImage: Decodable { let bufferView: Int }
  struct Accessor: Decodable {
    let bufferView: Int
    let byteOffset: Int?
    let componentType: Int
    let count: Int
    let type: String
  }
  struct BufferView: Decodable {
    let byteOffset: Int?
    let byteLength: Int
    let byteStride: Int?
  }

  let extensionsRequired: [String]?
  let nodes: [ModelNode]
  let meshes: [ModelMesh]
  let materials: [Material]
  let textures: [ModelTexture]
  let images: [ModelImage]
  let accessors: [Accessor]
  let bufferViews: [BufferView]
}

private let SUPPORTED_EXTENSIONS = ["EXT_texture_webp", "KHR_mesh_quantization"]
private let COMPONENTS = ["SCALAR": 1, "VEC2": 2, "VEC3": 3]

private func openGlb(_ name: String) throws -> (gltf: Gltf, binary: Data) {
  let file = try Data(contentsOf: assetURL(name))
  let jsonLength = Int(file.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 12, as: UInt32.self) })
  let gltf = try JSONDecoder().decode(Gltf.self, from: file.subdata(in: 20..<20 + jsonLength))
  let unsupported = (gltf.extensionsRequired ?? []).filter { !SUPPORTED_EXTENSIONS.contains($0) }
  if !unsupported.isEmpty { throw AssetError(message: "\(name) needs \(unsupported.joined(separator: ", "))") }
  return (gltf, file.subdata(in: 28 + jsonLength..<file.count))
}

private func readAccessor(_ gltf: Gltf, _ binary: Data, _ index: Int, isIndices: Bool) throws -> (values: [Double], itemSize: Int) {
  let accessor = gltf.accessors[index]
  let view = gltf.bufferViews[accessor.bufferView]
  let sizes = [5120: (size: 1, largest: 127.0), 5123: (2, 65535), 5125: (4, 1), 5126: (4, 1)]
  guard let (size, largest) = sizes[accessor.componentType], let itemSize = COMPONENTS[accessor.type] else {
    throw AssetError(message: "Unsupported model data \(accessor.componentType) \(accessor.type)")
  }
  let start = (view.byteOffset ?? 0) + (accessor.byteOffset ?? 0)
  let stride = view.byteStride ?? size * itemSize
  let divisor = isIndices ? 1 : largest
  return binary.withUnsafeBytes { bytes in
    func read(_ offset: Int) -> Double {
      switch accessor.componentType {
      case 5120: Double(bytes.loadUnaligned(fromByteOffset: offset, as: Int8.self))
      case 5123: Double(bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
      case 5125: Double(bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
      default: Double(bytes.loadUnaligned(fromByteOffset: offset, as: Float.self))
      }
    }
    let values = (0..<accessor.count * itemSize).map { read(start + $0 / itemSize * stride + $0 % itemSize * size) / divisor }
    return (values, itemSize)
  }
}

func loadModel(_ name: String) throws -> [(group: Node, meshes: [Mesh])] {
  let (gltf, binary) = try openGlb(name)
  let images = try gltf.images.map { image in
    let view = gltf.bufferViews[image.bufferView]
    let start = view.byteOffset ?? 0
    return try decodeImage(binary.subdata(in: start..<start + view.byteLength), name: name)
  }

  func textureFor(_ ref: TextureRef?, isSrgb: Bool) -> Texture? {
    guard let ref else { return nil }
    let texture = gltf.textures[ref.index]
    let image = images[texture.extensions?.EXT_texture_webp?.source ?? texture.source ?? 0]
    return Texture(image, TextureOptions(isSrgb: isSrgb, isRepeating: true, isFlipped: false))
  }
  let materials = gltf.materials.map { source in
    StandardMaterial {
      let surface = source.pbrMetallicRoughness
      let factor = surface.baseColorFactor ?? [1, 1, 1, 1]
      let coat = source.extensions?.KHR_materials_clearcoat
      $0.name = source.name
      $0.color = Color(factor[0], factor[1], factor[2])
      $0.opacity = factor[3]
      $0.isTransparent = source.alphaMode == "BLEND"
      $0.writesDepth = !$0.isTransparent
      $0.isDoubleSided = source.doubleSided ?? false
      $0.map = textureFor(surface.baseColorTexture, isSrgb: true)
      $0.normalMap = textureFor(source.normalTexture, isSrgb: false)
      $0.roughnessMap = textureFor(surface.metallicRoughnessTexture, isSrgb: false)
      $0.roughness = surface.roughnessFactor ?? 1
      $0.metalness = surface.metallicFactor ?? 1
      $0.clearcoat = coat?.clearcoatFactor ?? 0
      $0.clearcoatRoughness = coat?.clearcoatRoughnessFactor ?? 0
    }
  }

  return try gltf.nodes.map { node in
    if node.rotation != nil || node.scale != nil || node.matrix != nil || node.skin != nil { throw AssetError(message: "\(node.name) is not baked") }
    let group = Node()
    group.name = node.name
    if let place = node.translation { group.position = Vector3(place[0], place[1], place[2]) }
    let meshes = try gltf.meshes[node.mesh].primitives.map { primitive in
      let geometry = Geometry()
      for (name, semantic) in [("position", "POSITION"), ("normal", "NORMAL"), ("uv", "TEXCOORD_0")] {
        guard let accessor = primitive.attributes[semantic] else { throw AssetError(message: "\(node.name) has no \(semantic)") }
        let (values, itemSize) = try readAccessor(gltf, binary, accessor, isIndices: false)
        geometry.setAttribute(name, VertexAttribute(values.map(Float.init), itemSize: itemSize))
      }
      let indices = try readAccessor(gltf, binary, primitive.indices, isIndices: true).values
      geometry.index = IndexAttribute(indices.map(UInt32.init), itemSize: 1)
      return Mesh(geometry, materials[primitive.material])
    }
    group.add(meshes)
    return (group, meshes)
  }
}
