import Metal
import PowerstageCore
import simd

struct VertexLayout: OptionSet, Hashable {
  let rawValue: Int
  static let uv = VertexLayout(rawValue: 1)
  static let color = VertexLayout(rawValue: 2)
  static let road = VertexLayout(rawValue: 4)
  static let garment = VertexLayout(rawValue: 8)
  static let track = VertexLayout(rawValue: 16)

  /// Offsets in bytes: position (float3) at 0 and normal (short4) at 12 are always there.
  func offset(of part: VertexLayout) -> Int {
    var offset = 20
    for (candidate, size) in [(VertexLayout.uv, 8), (.color, 8), (.road, 16), (.garment, 16), (.track, 4)] {
      if candidate == part { return offset }
      if contains(candidate) { offset += size }
    }
    return offset
  }

  var stride: Int { offset(of: []) }

  var descriptor: MTLVertexDescriptor {
    let descriptor = MTLVertexDescriptor()
    let parts: [(index: Int, format: MTLVertexFormat, offset: Int, isPresent: Bool)] = [
      (0, .float3, 0, true),
      (1, .short4Normalized, 12, true),
      (2, .float2, offset(of: .uv), contains(.uv)),
      (3, .half4, offset(of: .color), contains(.color)),
      (4, .float4, offset(of: .road), contains(.road)),
      (5, .float4, offset(of: .garment), contains(.garment)),
      (6, .float, offset(of: .track), contains(.track)),
    ]
    for part in parts where part.isPresent {
      descriptor.attributes[part.index].format = part.format
      descriptor.attributes[part.index].offset = part.offset
      descriptor.attributes[part.index].bufferIndex = GpuMemory.vertexBufferIndex
    }
    descriptor.layouts[GpuMemory.vertexBufferIndex].stride = stride
    return descriptor
  }
}

final class GpuGeometry {
  var vertices: MTLBuffer
  let layout: VertexLayout
  var version: Int

  init(vertices: MTLBuffer, layout: VertexLayout, version: Int) {
    self.vertices = vertices
    self.layout = layout
    self.version = version
  }
}

final class GpuTexture {
  let texture: MTLTexture
  let sampler: MTLSamplerState

  init(texture: MTLTexture, sampler: MTLSamplerState) {
    self.texture = texture
    self.sampler = sampler
  }
}

final class GpuInstances {
  let buffer: MTLBuffer
  /// Centre and radius of each instance in the mesh's own space.
  let spheres: [SIMD4<Float>]

  init(buffer: MTLBuffer, spheres: [SIMD4<Float>]) {
    self.buffer = buffer
    self.spheres = spheres
  }
}

/// The instances that survived culling this frame, as indices. One buffer for each frame in flight.
final class VisibleInstances {
  private static let capacity = 1 << 17
  private let buffers: [MTLBuffer]
  private var frame = 0
  private var used = 0

  init(device: MTLDevice, frames: Int) {
    buffers = (0..<frames).compactMap { _ in device.makeBuffer(length: Self.capacity * 4, options: .storageModeShared) }
  }

  func beginFrame(_ frame: Int) { (self.frame, used) = (frame, 0) }

  /// Writes the indices of the spheres inside the planes and returns where they are.
  func cull(_ spheres: [SIMD4<Float>], placement: simd_float4x4, planes: [SIMD4<Float>]) -> (buffer: MTLBuffer, offset: Int, count: Int) {
    let buffer = buffers[frame]
    let start = used
    guard start + spheres.count <= Self.capacity else { return (buffer, 0, 0) }
    let target = buffer.contents().assumingMemoryBound(to: UInt32.self)
    // Planes moved into the mesh's space, so that the spheres need no transform. Placements never scale.
    let localPlanes = planes.map { $0 * placement }
    for (index, sphere) in spheres.enumerated() {
      let centre = SIMD4(sphere.x, sphere.y, sphere.z, 1)
      var isInside = true
      for plane in localPlanes where simd_dot(plane, centre) < -sphere.w { isInside = false }
      if !isInside { continue }
      target[used] = UInt32(index)
      used += 1
    }
    return (buffer, start * 4, used - start)
  }
}

final class GpuMemory {
  static let vertexBufferIndex = 10

  let device: MTLDevice
  private let queue: MTLCommandQueue

  init(device: MTLDevice, queue: MTLCommandQueue) {
    self.device = device
    self.queue = queue
  }

  private func makeBuffer(length: Int) -> MTLBuffer {
    guard let buffer = device.makeBuffer(length: max(length, 16), options: .storageModeShared) else { fatalError("Out of GPU memory for a buffer of \(length) bytes") }
    return buffer
  }

  func texture(_ source: Texture) -> GpuTexture {
    if let known = source.gpu as? GpuTexture { return known }
    let pixels = source.pixels()
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: source.options.isSrgb ? .rgba8Unorm_srgb : .rgba8Unorm, width: pixels.width, height: pixels.height, mipmapped: true)
    descriptor.storageMode = .private
    descriptor.usage = .shaderRead
    guard
      let texture = device.makeTexture(descriptor: descriptor),
      let staging = device.makeBuffer(bytes: pixels.rgba, length: pixels.rgba.count, options: .storageModeShared),
      let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder()
    else { fatalError("Out of GPU memory for a texture of \(pixels.width)x\(pixels.height)") }

    blit.copy(
      from: staging, sourceOffset: 0, sourceBytesPerRow: pixels.width * 4, sourceBytesPerImage: pixels.rgba.count,
      sourceSize: MTLSize(width: pixels.width, height: pixels.height, depth: 1),
      to: texture, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin())
    if texture.mipmapLevelCount > 1 { blit.generateMipmaps(for: texture) }
    blit.endEncoding()
    commands.commit()

    let sampling = MTLSamplerDescriptor()
    sampling.minFilter = .linear
    sampling.magFilter = .linear
    sampling.mipFilter = .linear
    sampling.sAddressMode = source.options.isRepeating ? .repeat : .clampToEdge
    sampling.tAddressMode = sampling.sAddressMode
    sampling.maxAnisotropy = max(1, min(4, source.options.anisotropy))
    let entry = GpuTexture(texture: texture, sampler: device.makeSamplerState(descriptor: sampling)!)
    source.gpu = entry
    return entry
  }

  func geometry(_ source: Geometry) -> GpuGeometry {
    let position = source.position
    guard let known = source.gpu as? GpuGeometry else {
      let entry = interleave(source)
      source.gpu = entry
      return entry
    }
    guard position.isDynamic, known.version != position.version else { return known }

    known.version = position.version
    if position.updateRanges.isEmpty {
      // Frames still in flight keep reading the old buffer.
      known.vertices = interleave(source).vertices
      return known
    }
    let stride = known.layout.stride
    for range in position.updateRanges {
      for vertex in range.lowerBound / 3..<range.upperBound / 3 {
        let target = known.vertices.contents().advanced(by: vertex * stride).assumingMemoryBound(to: Float.self)
        for axis in 0..<3 { target[axis] = position.array[vertex * 3 + axis] }
      }
    }
    position.updateRanges.removeAll(keepingCapacity: true)
    return known
  }

  private func interleave(_ source: Geometry) -> GpuGeometry {
    let attributes = source.attributes
    let parts: [(name: String, part: VertexLayout)] = [("uv", .uv), ("color", .color), ("roadOffset", .road), ("garment", .garment), ("trackOffset", .track)]
    let layout = VertexLayout(parts.filter { attributes[$0.name] != nil }.map(\.part))
    let count = source.position.count
    let stride = layout.stride
    let buffer = makeBuffer(length: count * stride)
    let base = buffer.contents()

    let (positions, normals) = (source.position.array, source.normal.array)
    for vertex in 0..<count {
      let target = base.advanced(by: vertex * stride)
      let position = target.assumingMemoryBound(to: Float.self)
      let normal = target.advanced(by: 12).assumingMemoryBound(to: Int16.self)
      for axis in 0..<3 {
        position[axis] = positions[vertex * 3 + axis]
        normal[axis] = Int16((max(-1, min(1, normals[vertex * 3 + axis])) * 32767).rounded())
      }
      normal[3] = 0
    }
    if let uvs = attributes["uv"]?.array { copyFloats(uvs, width: 2, to: base + layout.offset(of: .uv), stride: stride) }
    if let garments = attributes["garment"]?.array { copyFloats(garments, width: 4, to: base + layout.offset(of: .garment), stride: stride) }
    if let tracks = attributes["trackOffset"]?.array { copyFloats(tracks, width: 1, to: base + layout.offset(of: .track), stride: stride) }
    if let offsets = attributes["roadOffset"]?.array, let alongs = attributes["roadAlong"]?.array, let grounds = attributes["ground"]?.array {
      let start = base + layout.offset(of: .road)
      copyFloats(offsets, width: 1, to: start, stride: stride)
      copyFloats(alongs, width: 1, to: start + 4, stride: stride)
      copyFloats(grounds, width: 2, to: start + 8, stride: stride)
    }
    if let colors = attributes["color"]?.array {
      for vertex in 0..<count {
        let color = SIMD4<Float16>(Float16(colors[vertex * 3]), Float16(colors[vertex * 3 + 1]), Float16(colors[vertex * 3 + 2]), 1)
        base.storeBytes(of: color, toByteOffset: vertex * stride + layout.offset(of: .color), as: SIMD4<Float16>.self)
      }
    }
    source.position.updateRanges.removeAll(keepingCapacity: true)
    return GpuGeometry(vertices: buffer, layout: layout, version: source.position.version)
  }

  private func copyFloats(_ values: [Float], width: Int, to start: UnsafeMutableRawPointer, stride: Int) {
    for vertex in 0..<values.count / width {
      let target = start.advanced(by: vertex * stride).assumingMemoryBound(to: Float.self)
      for part in 0..<width { target[part] = values[vertex * width + part] }
    }
  }

  func index(_ source: IndexAttribute) -> MTLBuffer {
    if let known = source.gpu as? MTLBuffer { return known }
    let buffer = makeBuffer(length: source.array.count * 4)
    source.array.withUnsafeBytes { buffer.contents().copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
    source.gpu = buffer
    return buffer
  }

  func instances(_ mesh: InstancedMesh) -> GpuInstances {
    if let known = mesh.gpu as? GpuInstances { return known }
    let buffer = makeBuffer(length: mesh.matrices.count * MemoryLayout<InstanceData>.stride)
    let target = buffer.contents().bindMemory(to: InstanceData.self, capacity: mesh.matrices.count)
    for (index, matrix) in mesh.matrices.enumerated() {
      target[index] = InstanceData(matrix: matrix, color: SIMD4(mesh.colors?[index] ?? Color(1, 1, 1), 1))
    }
    let part = mesh.geometry.boundingSphere
    let spheres = mesh.matrices.map { matrix in
      let centre = matrix * SIMD4(part.centre, 1)
      let scale = [matrix.columns.0, matrix.columns.1, matrix.columns.2].map(simd_length).max() ?? 1
      // Some room, because a mesh may switch to a slightly larger level of detail later.
      return SIMD4(centre.x, centre.y, centre.z, part.radius * scale * 1.15)
    }
    let entry = GpuInstances(buffer: buffer, spheres: spheres)
    mesh.gpu = entry
    return entry
  }
}
