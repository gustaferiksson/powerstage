import Foundation
import Metal
import PowerstageCore
import simd

private let environmentSize = 512

private func unique<Item: AnyObject>(_ items: [Item]) -> [Item] {
  Dictionary(items.map { (ObjectIdentifier($0), $0) }, uniquingKeysWith: { first, _ in first }).values.map { $0 }
}

public struct SceneCounts {
  public var draws = 0
  public var triangles = 0
  public var shadowDraws = 0
  public var shadowTriangles = 0
}

/// GL clip space to Metal's: depth from -1..1 to 0..1.
private let toMetalDepth = simd_float4x4([1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0.5, 0], [0, 0, 0.5, 1])
private let framesInFlight = 3

public final class Renderer {
  private final class PreparedSky {
    let panorama: MTLTexture
    let environment: MTLTexture
    let shadow: MTLTexture

    init(panorama: MTLTexture, environment: MTLTexture, shadow: MTLTexture) {
      self.panorama = panorama
      self.environment = environment
      self.shadow = shadow
    }
  }

  /// What is drawn without a material.
  private struct Backdrop {
    let sky: MTLRenderPipelineState
    let points: MTLRenderPipelineState

    init(_ shaders: ShaderLibrary, macros: [String]) throws {
      sky = try shaders.pipeline("scene", file: "Environment.metal", vertex: "fullscreenVertex", fragment: "backgroundFragment", macros: macros, configure: configureScenePass)
      points = try shaders.pipeline("scene", file: "Points.metal", vertex: "pointVertex", fragment: "pointFragment", macros: macros) {
        configureScenePass($0)
        enableBlending($0)
      }
    }
  }

  private struct Item {
    let mesh: Mesh
    let depth: Float
  }

  public let device: MTLDevice
  public let queue: MTLCommandQueue
  private let outputFormat: MTLPixelFormat
  public private(set) var counts = SceneCounts()
  private let shaders: ShaderLibrary
  private let memory: GpuMemory
  private let preparing = NSLock()
  private let visible: VisibleInstances
  private let post: Post
  private let byDay: Backdrop
  private let byNight: Backdrop
  private let writingDepth: MTLDepthStencilState
  private let readingDepth: MTLDepthStencilState
  private var skies: [ObjectIdentifier: PreparedSky] = [:]
  private var pointBuffers: [ObjectIdentifier: [MTLBuffer]] = [:]
  private var frameIndex = 0
  private var isNight = false
  /// The clock of flags, crowds and smoke.
  private var time: Float = 0
  private var meshes: [Mesh] = []
  private var points: [Points] = []
  private var opaque: [Item] = []
  private var transparent: [Item] = []

  public init(device: MTLDevice, outputFormat: MTLPixelFormat) throws {
    guard let queue = device.makeCommandQueue() else { throw RenderError(message: "No command queue") }
    self.device = device
    self.queue = queue
    self.outputFormat = outputFormat
    shaders = ShaderLibrary(device: device)
    memory = GpuMemory(device: device, queue: queue)
    visible = VisibleInstances(device: device, frames: framesInFlight)
    post = try Post(shaders: shaders, outputFormat: outputFormat)
    byDay = try Backdrop(shaders, macros: [])
    byNight = try Backdrop(shaders, macros: ["NIGHT"])
    let depth = MTLDepthStencilDescriptor()
    depth.depthCompareFunction = .lessEqual
    readingDepth = device.makeDepthStencilState(descriptor: depth)!
    depth.isDepthWriteEnabled = true
    writingDepth = device.makeDepthStencilState(descriptor: depth)!
  }

  public var lines: Int { post.size.height }

  /// The size of the scene in 16:9. The film pass scales it to the size of the output.
  public func resize(height: Int, aspect: Double = 16.0 / 9) throws {
    let width = max(1, Int(Double(height) * aspect))
    guard post.size != (width, height) else { return }
    try post.resize(width: width, height: height)
  }

  private func gpuMaterial(_ material: StandardMaterial) -> GpuMaterial {
    if let known = material.gpu as? GpuMaterial { return known }
    let entry = GpuMaterial(textures: textureSlots(of: material).map { ($0.slot, memory.texture($0.texture)) })
    material.gpu = entry
    return entry
  }

  private func pipeline(_ material: StandardMaterial, layout: VertexLayout, isInstanced: Bool, use: GpuMaterial.Use) throws -> MTLRenderPipelineState {
    try gpuMaterial(material).pipeline(layout: layout, isInstanced: isInstanced, isNight: isNight, use: use) {
      let macros = shaderMacros(for: material, layout: layout, isInstanced: isInstanced, isNight: isNight)
      let isCutOut = material.alphaTest > 0 && material.map != nil
      if use == .shadow {
        return try shaders.pipeline("shadow", file: "Standard.metal", vertex: "shadowVertex", fragment: isCutOut ? "shadowFragment" : nil, macros: macros) {
          $0.vertexDescriptor = layout.descriptor
          $0.depthAttachmentPixelFormat = .depth16Unorm
        }
      }
      return try shaders.pipeline("scene", file: "Standard.metal", vertex: "standardVertex", fragment: "standardFragment", macros: macros) {
        configureScenePass($0)
        $0.vertexDescriptor = layout.descriptor
        $0.isAlphaToCoverageEnabled = material.hasAlphaToCoverage
        if material.isTransparent { enableBlending($0) }
      }
    }
  }

  private func filledMeshes(_ node: Node) -> [Mesh] {
    var found: [Mesh] = []
    node.traverse {
      guard let mesh = $0 as? Mesh, (mesh as? InstancedMesh)?.matrices.isEmpty != true else { return }
      found.append(mesh)
    }
    return found
  }

  /// Decodes, uploads and compiles a whole stage on all cores. Only for loading: nothing else may use the scene meanwhile.
  public func prepareStage(_ scene: Scene) throws {
    isNight = scene.sky?.lights != nil
    let meshes = filledMeshes(scene)
    let materials = Dictionary(grouping: meshes) { ObjectIdentifier($0.material) }.values.map { $0 }

    let geometries = unique(meshes.flatMap { [$0.geometry, $0.shadowGeometry].compactMap { $0 } })
    DispatchQueue.concurrentPerform(iterations: geometries.count) { _ = memory.geometry(geometries[$0]) }

    let textures = unique(materials.flatMap { textureSlots(of: $0[0].material).map(\.texture) } + [scene.sky?.panorama].compactMap { $0 })
    DispatchQueue.concurrentPerform(iterations: textures.count) { _ = memory.texture(textures[$0]) }

    // Errors come up again below, where they can be thrown.
    let variants = Array(Set(meshes.map { shaderMacros(for: $0.material, layout: memory.geometry($0.geometry).layout, isInstanced: $0 is InstancedMesh, isNight: isNight) }))
    DispatchQueue.concurrentPerform(iterations: variants.count) { _ = try? shaders.library(file: "Standard.metal", macros: variants[$0]) }
    DispatchQueue.concurrentPerform(iterations: materials.count) { slot in
      for mesh in materials[slot] { try? preparePipelines(mesh) }
    }

    try prepare(scene)
    if let sky = scene.sky { _ = try preparedSky(sky) }
    let commands = queue.makeCommandBuffer()
    commands?.commit()
    commands?.waitUntilCompleted()
  }

  /// Frees what belongs to the last stage and is not freed with its scene.
  public func forgetStage() {
    meshes.removeAll()
    points.removeAll()
    opaque.removeAll()
    transparent.removeAll()
    skies.removeAll()
    pointBuffers.removeAll()
  }

  private func preparePipelines(_ mesh: Mesh) throws {
    let layout = memory.geometry(mesh.geometry).layout
    _ = try pipeline(mesh.material, layout: layout, isInstanced: mesh is InstancedMesh, use: .scene)
    if mesh.castShadow { _ = try pipeline(mesh.material, layout: layout, isInstanced: mesh is InstancedMesh, use: .shadow) }
  }

  /// Uploads and compiles everything below `node`. Safe on any thread while the node is not in the scene yet.
  public func prepare(_ node: Node) throws {
    preparing.lock()
    defer { preparing.unlock() }
    for mesh in filledMeshes(node) {
      if let instanced = mesh as? InstancedMesh { _ = memory.instances(instanced) }
      if let index = mesh.geometry.index { _ = memory.index(index) }
      if let shadow = mesh.shadowGeometry {
        _ = memory.geometry(shadow)
        if let index = shadow.index { _ = memory.index(index) }
      }
      _ = mesh.boundingSphere
      try preparePipelines(mesh)
    }
  }

  private func preparedSky(_ sky: Sky) throws -> PreparedSky {
    if let known = skies[ObjectIdentifier(sky)] { return known }
    let panorama = memory.texture(sky.panorama).texture
    let environment = try EnvironmentFilter(shaders: shaders, queue: queue).filter(panorama: panorama, rotation: sky.rotation, size: environmentSize)
    let size = sky.sun.shadow.size
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth16Unorm, width: size, height: size, mipmapped: false)
    descriptor.storageMode = .private
    descriptor.usage = [.renderTarget, .shaderRead]
    guard let shadow = device.makeTexture(descriptor: descriptor) else { throw RenderError(message: "No memory for the shadow map") }
    let entry = PreparedSky(panorama: panorama, environment: environment, shadow: shadow)
    skies[ObjectIdentifier(sky)] = entry
    return entry
  }

  /// Renders a few frames that nobody sees, because the first use of a stage's textures and pipelines takes the GPU several frames.
  public func warmUp(scene: Scene, camera: PerspectiveCamera, film: FilmOptions) throws {
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: outputFormat, width: post.size.width, height: lines, mipmapped: false)
    descriptor.usage = .renderTarget
    descriptor.storageMode = .private
    guard let target = device.makeTexture(descriptor: descriptor) else { return }
    for _ in 0..<framesInFlight {
      guard let commands = queue.makeCommandBuffer() else { return }
      try render(scene: scene, camera: camera, film: film, time: 0, commands: commands) { target }
      commands.commit()
      commands.waitUntilCompleted()
    }
  }

  /// `output` is asked for as late as possible, so that a drawable is held only briefly.
  public func render(scene: Scene, camera: PerspectiveCamera, film: FilmOptions, time: Double, commands: MTLCommandBuffer, output: () -> MTLTexture?) throws {
    self.time = Float(time)
    guard let sky = scene.sky else { return }
    let prepared = try preparedSky(sky)
    beginFrame(scene)
    let (clip, lookup) = sunMatrices(sky.sun)
    try encodeShadows(into: commands, target: prepared.shadow, clip: clip)
    try encodeScene(into: commands, scene: scene, sky: sky, prepared: prepared, camera: camera, lookup: lookup)
    post.encodeBloom(into: commands)
    guard let target = output() else { return }
    post.encodeFilm(into: commands, output: target, options: film)
  }

  /// GPU milliseconds of each pass, each run alone.
  public func profile(scene: Scene, camera: PerspectiveCamera, film: FilmOptions, time: Double, output: MTLTexture) throws -> [(name: String, milliseconds: Double)] {
    self.time = Float(time)
    guard let sky = scene.sky else { return [] }
    let prepared = try preparedSky(sky)
    beginFrame(scene)
    let (clip, lookup) = sunMatrices(sky.sun)
    let passes: [(String, (MTLCommandBuffer) throws -> Void)] = [
      ("shadows", { try self.encodeShadows(into: $0, target: prepared.shadow, clip: clip) }),
      ("scene", { try self.encodeScene(into: $0, scene: scene, sky: sky, prepared: prepared, camera: camera, lookup: lookup) }),
      ("bloom", { self.post.encodeBloom(into: $0) }),
      ("film", { self.post.encodeFilm(into: $0, output: output, options: film) }),
    ]
    return try passes.map { name, encode in
      guard let commands = queue.makeCommandBuffer() else { return (name, 0) }
      try encode(commands)
      commands.commit()
      commands.waitUntilCompleted()
      return (name, (commands.gpuEndTime - commands.gpuStartTime) * 1000)
    }
  }

  private func beginFrame(_ scene: Scene) {
    frameIndex = (frameIndex + 1) % framesInFlight
    visible.beginFrame(frameIndex)
    counts = SceneCounts()
    isNight = scene.sky?.lights != nil
    scene.updateWorld()
    collect(scene)
  }

  private func encodeScene(into commands: MTLCommandBuffer, scene: Scene, sky: Sky, prepared: PreparedSky, camera: PerspectiveCamera, lookup: simd_float4x4) throws {
    guard let pass = post.scenePass else { return }
    var frame = frameUniforms(scene: scene, sky: sky, camera: camera, lookup: lookup, shadowSize: prepared.shadow.width)
    let planes = frustumPlanes(camera.projection * camera.view)
    sortVisible(planes: planes, view: camera.view)
    guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
    encoder.setFrontFacing(.counterClockwise)
    encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
    encoder.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
    encoder.setFragmentTexture(prepared.environment, index: 0)
    encoder.setFragmentTexture(prepared.shadow, index: 1)
    if let lights = sky.lights {
      var night = NightUniforms(lights, view: camera.view)
      encoder.setFragmentBytes(&night, length: MemoryLayout<NightUniforms>.stride, index: 3)
      encoder.setVertexBytes(&night, length: MemoryLayout<NightUniforms>.stride, index: 6)
    }
    try drawMeshes(opaque, planes: planes, encoder: encoder)

    encoder.setRenderPipelineState((isNight ? byNight : byDay).sky)
    encoder.setDepthStencilState(readingDepth)
    encoder.setCullMode(.none)
    encoder.setDepthBias(0, slopeScale: 0, clamp: 0)
    encoder.setFragmentTexture(prepared.panorama, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

    encoder.setFragmentTexture(prepared.environment, index: 0)
    try drawMeshes(transparent, planes: planes, encoder: encoder)
    drawPoints(encoder: encoder, frame: &frame)
    encoder.endEncoding()
  }

  private func collect(_ scene: Scene) {
    meshes.removeAll(keepingCapacity: true)
    points.removeAll(keepingCapacity: true)
    collect(below: scene)
  }

  private func collect(below node: Node) {
    guard node.visible else { return }
    if let cloud = node as? Points { points.append(cloud) }
    if let mesh = node as? Mesh, (mesh as? InstancedMesh)?.matrices.isEmpty != true { meshes.append(mesh) }
    for child in node.children { collect(below: child) }
  }

  private func sortVisible(planes: [SIMD4<Float>], view: simd_float4x4) {
    let forward = SIMD4(view.columns.0.z, view.columns.1.z, view.columns.2.z, 0)
    opaque.removeAll(keepingCapacity: true)
    transparent.removeAll(keepingCapacity: true)
    for mesh in meshes where isInside(mesh, planes) {
      let item = Item(mesh: mesh, depth: -simd_dot(forward, mesh.matrixWorld.columns.3))
      if mesh.material.isTransparent { transparent.append(item) } else { opaque.append(item) }
    }
    // Cut-outs go last: they stop the tile GPU from rejecting hidden fragments before shading.
    opaque.sort { a, b in
      let (isCutOutA, isCutOutB) = (a.mesh.material.alphaTest > 0, b.mesh.material.alphaTest > 0)
      return isCutOutA == isCutOutB ? a.depth < b.depth : isCutOutB
    }
    transparent.sort { a, b in a.mesh.renderOrder == b.mesh.renderOrder ? a.depth > b.depth : a.mesh.renderOrder < b.mesh.renderOrder }
  }

  private func frameUniforms(scene: Scene, sky: Sky, camera: PerspectiveCamera, lookup: simd_float4x4, shadowSize: Int) -> FrameUniforms {
    let (sun, view) = (sky.sun, camera.view)
    let projection = toMetalDepth * camera.projection
    var turnOnly = view
    turnOnly.columns.3 = SIMD4(0, 0, 0, 1)
    let (across, down) = (projection.columns.0.x, projection.columns.1.y)
    let pixelToView = SIMD4<Float>(
      2 / Float(post.size.width) / across, -2 / Float(post.size.height) / down,
      (projection.columns.2.x - 1) / across, (projection.columns.2.y + 1) / down)
    var frame = FrameUniforms(
      viewMatrix: view, projectionMatrix: projection, shadowMatrix: lookup * view.inverse, unproject: (projection * turnOnly).inverse, pixelToView: pixelToView,
      sunDirection: view * SIMD4(sun.direction, 0), sunWorldDirection: SIMD4(sun.direction, 0), sunColor: SIMD4(sun.color, 0),
      ambientColor: SIMD4(sky.ambient, 0), fogColor: SIMD4(sky.fog.color, 0), fogSunTint: SIMD4(sky.fog.sunTint, 0), fogDensity: sky.fog.density,
      environmentIntensity: sky.intensity, shadowNormalBias: sun.shadow.normalBias, shadowBias: sun.shadow.bias, shadowTexel: sun.shadow.spread / Float(shadowSize),
      panoramaRotation: sky.rotation, time: time, lightCount: Int32(min(6, scene.lights.count)))
    if !scene.lights.isEmpty {
      withUnsafeMutablePointer(to: &frame.lightPosition) { positions in
        withUnsafeMutablePointer(to: &frame.lightColor) { colors in
          let posBuf = UnsafeMutableRawPointer(positions).assumingMemoryBound(to: SIMD4<Float>.self)
          let colBuf = UnsafeMutableRawPointer(colors).assumingMemoryBound(to: SIMD4<Float>.self)
          for (index, light) in scene.lights.prefix(6).enumerated() {
            let viewPos = view * SIMD4(light.position, 1)
            posBuf[index] = SIMD4(viewPos.x, viewPos.y, viewPos.z, 1 / max(light.radius * light.radius, 0.01))
            colBuf[index] = SIMD4(light.color, 0)
          }
        }
      }
    }
    return frame
  }

  private func encodeShadows(into commands: MTLCommandBuffer, target: MTLTexture, clip: simd_float4x4) throws {
    let pass = MTLRenderPassDescriptor()
    pass.depthAttachment.texture = target
    pass.depthAttachment.loadAction = .clear
    pass.depthAttachment.clearDepth = 1
    pass.depthAttachment.storeAction = .store
    guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
    encoder.setFrontFacing(.counterClockwise)
    encoder.setDepthStencilState(writingDepth)
    var projection = clip
    encoder.setVertexBytes(&projection, length: MemoryLayout<simd_float4x4>.stride, index: 0)
    let planes = frustumPlanes(clip)
    for mesh in meshes where mesh.castShadow && isInside(mesh, planes) {
      let source = mesh.shadowGeometry ?? mesh.geometry
      let geometry = memory.geometry(source)
      let material = mesh.material
      encoder.setRenderPipelineState(try pipeline(material, layout: geometry.layout, isInstanced: mesh is InstancedMesh, use: .shadow))
      encoder.setCullMode(material.isDoubleSided ? .none : .front)
      if material.alphaTest > 0 && material.map != nil { bind(material, to: encoder) }
      let triangles = draw(mesh, source, geometry: geometry, planes: planes, encoder: encoder)
      counts.shadowDraws += 1
      counts.shadowTriangles += triangles
    }
    encoder.endEncoding()
  }

  private func bind(_ material: StandardMaterial, to encoder: MTLRenderCommandEncoder) {
    var values = uniforms(for: material)
    encoder.setVertexBytes(&values, length: MemoryLayout<MaterialUniforms>.stride, index: 1)
    encoder.setFragmentBytes(&values, length: MemoryLayout<MaterialUniforms>.stride, index: 1)
    for (slot, entry) in gpuMaterial(material).textures {
      encoder.setFragmentTexture(entry.texture, index: slot)
      encoder.setFragmentSamplerState(entry.sampler, index: slot)
    }
  }

  private func drawMeshes(_ items: [Item], planes: [SIMD4<Float>], encoder: MTLRenderCommandEncoder) throws {
    var last: StandardMaterial?
    for item in items {
      let mesh = item.mesh
      let material = mesh.material
      let geometry = memory.geometry(mesh.geometry)
      encoder.setRenderPipelineState(try pipeline(material, layout: geometry.layout, isInstanced: mesh is InstancedMesh, use: .scene))
      if last !== material {
        bind(material, to: encoder)
        encoder.setDepthStencilState(material.writesDepth ? writingDepth : readingDepth)
        encoder.setDepthBias(material.polygonOffset, slopeScale: material.polygonOffset, clamp: 0)
        encoder.setCullMode(material.isDoubleSided ? .none : .back)
        last = material
      }
      if material.isTransparent && material.isDoubleSided {
        encoder.setCullMode(.front)
        counts.triangles += draw(mesh, mesh.geometry, geometry: geometry, planes: planes, encoder: encoder)
        encoder.setCullMode(.back)
        last = nil
      }
      counts.triangles += draw(mesh, mesh.geometry, geometry: geometry, planes: planes, encoder: encoder)
      counts.draws += 1
    }
  }

  /// Returns the number of triangles.
  private func draw(_ mesh: Mesh, _ source: Geometry, geometry: GpuGeometry, planes: [SIMD4<Float>], encoder: MTLRenderCommandEncoder) -> Int {
    var values = DrawUniforms(modelMatrix: mesh.matrixWorld, receivesShadow: mesh.receiveShadow ? 1 : 0)
    encoder.setVertexBytes(&values, length: MemoryLayout<DrawUniforms>.stride, index: 2)
    encoder.setFragmentBytes(&values, length: MemoryLayout<DrawUniforms>.stride, index: 2)
    encoder.setVertexBuffer(geometry.vertices, offset: 0, index: GpuMemory.vertexBufferIndex)
    var instanceCount = 1
    if let instanced = mesh as? InstancedMesh {
      let instances = memory.instances(instanced)
      let shown = visible.cull(instances.spheres, placement: mesh.matrixWorld, planes: planes)
      if shown.count == 0 { return 0 }
      encoder.setVertexBuffer(instances.buffer, offset: 0, index: 3)
      encoder.setVertexBuffer(shown.buffer, offset: shown.offset, index: 4)
      instanceCount = shown.count
    }
    guard let index = source.index else {
      let count = source.position.count
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: count, instanceCount: instanceCount)
      return count / 3 * instanceCount
    }
    encoder.drawIndexedPrimitives(
      type: .triangle, indexCount: index.array.count, indexType: .uint32, indexBuffer: memory.index(index), indexBufferOffset: 0, instanceCount: instanceCount)
    return index.array.count / 3 * instanceCount
  }

  private func drawPoints(encoder: MTLRenderCommandEncoder, frame: inout FrameUniforms) {
    encoder.setRenderPipelineState((isNight ? byNight : byDay).points)
    encoder.setDepthStencilState(readingDepth)
    encoder.setCullMode(.none)
    encoder.setDepthBias(0, slopeScale: 0, clamp: 0)
    for cloud in points {
      let (geometry, material) = (cloud.geometry, cloud.material)
      let arrays = ["position", "size", "opacity", "ground"].compactMap { geometry.attributes[$0]?.array }
      let puff = memory.texture(material.puff)
      let length = arrays.reduce(0) { $0 + $1.count * 4 }
      guard arrays.count == 4, let buffer = pointBuffer(for: cloud, length: length) else { continue }
      var offset = 0
      for (slot, array) in arrays.enumerated() {
        array.withUnsafeBytes { buffer.contents().advanced(by: offset).copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        encoder.setVertexBuffer(buffer, offset: offset, index: slot + 2)
        offset += array.count * 4
      }
      frame.pixelScale = material.pixelScale
      var look = PointLook(shade: SIMD4(material.shade, 0), sunlit: SIMD4(material.sunlit, 0), modelMatrix: cloud.matrixWorld, toCabin: material.toCabin * frame.viewMatrix.inverse)
      encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
      encoder.setVertexBytes(&look, length: MemoryLayout<PointLook>.stride, index: 1)
      encoder.setFragmentBytes(&look, length: MemoryLayout<PointLook>.stride, index: 1)
      encoder.setFragmentTexture(puff.texture, index: 0)
      encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: geometry.position.count)
    }
  }

  private func pointBuffer(for cloud: Points, length: Int) -> MTLBuffer? {
    let key = ObjectIdentifier(cloud)
    if pointBuffers[key] == nil {
      pointBuffers[key] = (0..<framesInFlight).compactMap { _ in device.makeBuffer(length: length, options: .storageModeShared) }
    }
    return pointBuffers[key]?[frameIndex]
  }
}

private func configureScenePass(_ descriptor: MTLRenderPipelineDescriptor) {
  descriptor.colorAttachments[0].pixelFormat = Post.sceneFormat
  descriptor.depthAttachmentPixelFormat = Post.depthFormat
  descriptor.rasterSampleCount = Post.samples
}

private func enableBlending(_ descriptor: MTLRenderPipelineDescriptor) {
  guard let color = descriptor.colorAttachments[0] else { return }
  color.isBlendingEnabled = true
  color.sourceRGBBlendFactor = .sourceAlpha
  color.destinationRGBBlendFactor = .oneMinusSourceAlpha
  color.sourceAlphaBlendFactor = .one
  color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
}

private func sunMatrices(_ sun: Sun) -> (clip: simd_float4x4, lookup: simd_float4x4) {
  let (radius, far) = (sun.shadow.radius, sun.shadow.far)
  let target = Vector3(sun.target)
  let eye = target + Vector3(sun.direction) * Double(sun.distance)
  let projection = simd_float4x4([1 / radius, 0, 0, 0], [0, 1 / radius, 0, 0], [0, 0, -2 / (far - 1), 0], [0, 0, -(far + 1) / (far - 1), 1])
  let clip = toMetalDepth * projection * viewFrom(eye: eye, target: target, up: Vector3(0, 1, 0)).float
  // Texture rows run downwards, so y flips between clip space and the lookup.
  let toUnit = simd_float4x4([0.5, 0, 0, 0], [0, -0.5, 0, 0], [0, 0, 1, 0], [0.5, 0.5, 0, 1])
  return (clip, toUnit * clip)
}

private func frustumPlanes(_ matrix: simd_float4x4) -> [SIMD4<Float>] {
  let rows = matrix.transpose
  return [rows.columns.0, rows.columns.1, rows.columns.2].flatMap { axis in
    [rows.columns.3 + axis, rows.columns.3 - axis].map { $0 / simd_length(SIMD3($0.x, $0.y, $0.z)) }
  }
}

private func isInside(_ mesh: Mesh, _ planes: [SIMD4<Float>]) -> Bool {
  guard mesh.frustumCulled else { return true }
  let sphere = mesh.boundingSphere
  let centre = mesh.matrixWorld * SIMD4(sphere.centre, 1)
  return planes.allSatisfy { simd_dot($0, centre) > -sphere.radius }
}
