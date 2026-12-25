import simd

// Double, because chunks sit up to 4 km from zero under a root at minus the origin.
public class Node {
  public var name = ""
  public var visible = true
  public var position = Vector3()
  public var rotation = Euler()
  public private(set) var matrixWorld = matrix_identity_float4x4
  public private(set) var children: [Node] = []
  private var world = matrix_identity_double4x4
  private var local = matrix_identity_double4x4
  private var placed: (position: Vector3, rotation: Euler)?

  public init() {}

  public func add(_ objects: Node...) { children.append(contentsOf: objects) }
  public func add(_ objects: [Node]) { children.append(contentsOf: objects) }
  public func remove(_ objects: Node...) {
    children.removeAll { child in objects.contains { $0 === child } }
  }

  public func traverse(_ visit: (Node) -> Void) {
    visit(self)
    for child in children { child.traverse(visit) }
  }

  public func updateWorld() { updateWorld(parent: nil, hasParentMoved: false) }

  private func updateWorld(parent: Matrix4?, hasParentMoved: Bool) {
    let hasMoved = placed == nil || placed!.position != position || placed!.rotation != rotation
    if hasMoved {
      placed = (position, rotation)
      local = Matrix4(position: position, rotation: rotation.quaternion, scale: .one)
    }
    let isStale = hasMoved || hasParentMoved
    if isStale {
      world = parent.map { $0 * local } ?? local
      matrixWorld = world.float
    }
    for child in children { child.updateWorld(parent: world, hasParentMoved: isStale) }
  }
}

public class Mesh: Node {
  public var geometry: Geometry
  public var shadowGeometry: Geometry?
  public let material: StandardMaterial
  public var castShadow = false
  public var receiveShadow = false
  public var frustumCulled = true
  public var renderOrder = 0

  public init(_ geometry: Geometry, _ material: StandardMaterial) {
    self.geometry = geometry
    self.material = material
  }

  public var boundingSphere: Sphere { geometry.boundingSphere }
}

public final class InstancedMesh: Mesh {
  public let matrices: [simd_float4x4]
  public let colors: [Color]?
  public var gpu: AnyObject?
  private var sphere: Sphere?

  public init(_ geometry: Geometry, _ material: StandardMaterial, matrices: [Matrix4], colors: [Color]? = nil) {
    self.matrices = matrices.map(\.float)
    self.colors = colors
    super.init(geometry, material)
  }

  public override var boundingSphere: Sphere {
    if let sphere { return sphere }
    let part = geometry.boundingSphere
    let centres = matrices.map { matrix in
      let moved = matrix * SIMD4(part.centre, 1)
      return SIMD3(moved.x, moved.y, moved.z)
    }
    let middle = centres.reduce(SIMD3<Float>(), +) * (1 / Float(max(1, centres.count)))
    var radius: Float = 0
    for (centre, matrix) in zip(centres, matrices) {
      let scale = [matrix.columns.0, matrix.columns.1, matrix.columns.2].map { simd_length(SIMD3($0.x, $0.y, $0.z)) }.max()!
      radius = max(radius, simd_distance(centre, middle) + part.radius * scale)
    }
    let found = Sphere(centre: middle, radius: radius)
    sphere = found
    return found
  }
}

public final class Points: Node {
  public let geometry: Geometry
  public let material: PointsMaterial

  public init(_ geometry: Geometry, _ material: PointsMaterial) {
    self.geometry = geometry
    self.material = material
  }
}

public struct Fog {
  public var color: Color
  public var sunTint: Color
  public var density: Float

  public init(color: Color, sunTint: Color, density: Float) {
    (self.color, self.sunTint, self.density) = (color, sunTint, density)
  }
}

public struct ShadowSettings {
  public var size: Int
  public var radius: Float
  public var far: Float
  public var bias: Float
  public var normalBias: Float
  public var spread: Float

  public init(size: Int, radius: Float, far: Float, bias: Float, normalBias: Float, spread: Float = 1) {
    (self.size, self.radius, self.far, self.bias, self.normalBias, self.spread) = (size, radius, far, bias, normalBias, spread)
  }
}

public struct PointLight {
  public var position: SIMD3<Float>
  public var color: Color
  public var radius: Float

  public init(position: SIMD3<Float>, color: Color, radius: Float) {
    (self.position, self.color, self.radius) = (position, color, radius)
  }
}

public struct Sun {
  public var direction: SIMD3<Float>
  public var color: Color
  public var target = SIMD3<Float>()
  public var distance: Float
  public var shadow: ShadowSettings

  public init(direction: SIMD3<Float>, color: Color, distance: Float, shadow: ShadowSettings) {
    (self.direction, self.color, self.distance, self.shadow) = (direction, color, distance, shadow)
  }
}

public final class Sky {
  public let panorama: Texture
  public var rotation: Float
  public var intensity: Float
  public var ambient: Color
  public var fog: Fog
  public var sun: Sun
  /// Nil by day. At night the scene is drawn with the shaders that know these lights.
  public var lights: CarLights?

  public init(panorama: Texture, rotation: Float, intensity: Float, ambient: Color, fog: Fog, sun: Sun, lights: CarLights? = nil) {
    self.panorama = panorama
    self.rotation = rotation
    self.intensity = intensity
    self.ambient = ambient
    self.fog = fog
    self.sun = sun
    self.lights = lights
  }
}

public final class Scene: Node {
  public var sky: Sky?
  public var lights: [PointLight] = []
}
