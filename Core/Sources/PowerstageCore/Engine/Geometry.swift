import Foundation
import simd

public final class BufferAttribute<Element> {
  public var array: [Element]
  public let itemSize: Int
  public private(set) var version = 0
  public var isDynamic = false
  // Element ranges, not vertices; empty with a new version means everything changed.
  public var updateRanges: [Range<Int>] = []
  public var gpu: AnyObject?

  public init(_ array: [Element], itemSize: Int, isDynamic: Bool = false) {
    self.array = array
    self.itemSize = itemSize
    self.isDynamic = isDynamic
  }

  public var count: Int { array.count / itemSize }
  public func markChanged() { version += 1 }
}

public typealias VertexAttribute = BufferAttribute<Float>
public typealias IndexAttribute = BufferAttribute<UInt32>

extension BufferAttribute where Element == Float {
  @inline(__always) public func vector(_ vertex: Int) -> Vector3 {
    let base = vertex * itemSize
    return Vector3(Double(array[base]), Double(array[base + 1]), Double(array[base + 2]))
  }

  @inline(__always) public func set(_ vertex: Int, _ vector: Vector3) {
    let base = vertex * itemSize
    array[base] = Float(vector.x)
    array[base + 1] = Float(vector.y)
    array[base + 2] = Float(vector.z)
  }
}

public final class Geometry {
  public private(set) var attributes: [String: VertexAttribute] = [:]
  public var index: IndexAttribute?
  public var gpu: AnyObject?
  // Chunks built at the same time share geometry.
  private let sphereLock = NSLock()
  private var sphere: Sphere?

  public init() {}

  public var position: VertexAttribute { attributes["position"]! }
  public var normal: VertexAttribute { attributes["normal"]! }
  public var uv: VertexAttribute { attributes["uv"]! }

  @discardableResult
  public func setAttribute(_ name: String, _ attribute: VertexAttribute) -> Geometry {
    attributes[name] = attribute
    if name == "position" { sphere = nil }
    return self
  }

  public var boundingSphere: Sphere {
    sphereLock.lock()
    defer { sphereLock.unlock() }
    if let sphere { return sphere }
    let (low, high) = boundingBox
    let centre = (low + high) * 0.5
    let position = self.position
    var radius = 0.0
    for vertex in 0..<position.count { radius = max(radius, position.vector(vertex).distance(to: centre)) }
    let found = Sphere(centre: SIMD3<Float>(centre), radius: Float(radius))
    sphere = found
    return found
  }

  public var boundingBox: (min: Vector3, max: Vector3) {
    let position = self.position
    var low = Vector3(repeating: .infinity)
    var high = Vector3(repeating: -.infinity)
    for vertex in 0..<position.count {
      let point = position.vector(vertex)
      low = simd_min(low, point)
      high = simd_max(high, point)
    }
    return (low, high)
  }

  func mapVectors(_ attribute: VertexAttribute?, _ change: (Vector3) -> Vector3) {
    guard let attribute else { return }
    for vertex in 0..<attribute.count { attribute.set(vertex, change(attribute.vector(vertex))) }
    attribute.markChanged()
    sphere = nil
  }

  @discardableResult
  public func translate(_ x: Double, _ y: Double, _ z: Double) -> Geometry {
    let offset = Vector3(x, y, z)
    mapVectors(position) { $0 + offset }
    return self
  }

  @discardableResult
  func scale(_ size: Double) -> Geometry {
    mapVectors(position) { $0 * size }
    return self
  }

  @discardableResult
  func rotateX(_ angle: Double) -> Geometry {
    let (sine, cosine) = (sin(angle), cos(angle))
    let turn = { (vector: Vector3) in Vector3(vector.x, vector.y * cosine - vector.z * sine, vector.y * sine + vector.z * cosine) }
    mapVectors(position, turn)
    mapVectors(attributes["normal"], turn)
    return self
  }

  @discardableResult
  func rotateY(_ angle: Double) -> Geometry {
    let (sine, cosine) = (sin(angle), cos(angle))
    let turn = { (vector: Vector3) in Vector3(vector.x * cosine + vector.z * sine, vector.y, vector.z * cosine - vector.x * sine) }
    mapVectors(position, turn)
    mapVectors(attributes["normal"], turn)
    return self
  }

  func toNonIndexed() -> Geometry {
    guard let index else { return self }
    let flat = Geometry()
    for (name, attribute) in attributes {
      let itemSize = attribute.itemSize
      var values: [Float] = []
      values.reserveCapacity(index.count * itemSize)
      for source in index.array { values.append(contentsOf: attribute.array[Int(source) * itemSize..<(Int(source) + 1) * itemSize]) }
      flat.setAttribute(name, VertexAttribute(values, itemSize: itemSize))
    }
    return flat
  }

  func computeVertexNormals() {
    let position = self.position
    let corners = index?.array ?? (0..<UInt32(position.count)).map { $0 }
    let normals = VertexAttribute([Float](repeating: 0, count: position.count * 3), itemSize: 3)
    for corner in stride(from: 0, to: corners.count, by: 3) {
      let triangle = (Int(corners[corner]), Int(corners[corner + 1]), Int(corners[corner + 2]))
      let normal = faceNormal(position, triangle)
      for vertex in [triangle.0, triangle.1, triangle.2] { normals.set(vertex, normals.vector(vertex) + normal) }
    }
    setAttribute("normal", normals)
    mapVectors(normals) { $0.normalized }
  }
}

private func faceNormal(_ position: VertexAttribute, _ triangle: (Int, Int, Int)) -> Vector3 {
  let corner = position.vector(triangle.0)
  return (position.vector(triangle.1) - corner).cross(position.vector(triangle.2) - corner)
}

struct MeshArrays {
  var positions: [Double] = []
  var normals: [Double] = []
  var uvs: [Double] = []
  var colors: [Double] = []
  var indices: [Int] = []

  var vertexCount: Int { positions.count / 3 }

  func geometry() -> Geometry {
    let geometry = Geometry()
    geometry.setAttribute("position", VertexAttribute(positions.map(Float.init), itemSize: 3))
    if !indices.isEmpty { geometry.index = IndexAttribute(indices.map(UInt32.init), itemSize: 1) }
    if normals.isEmpty {
      geometry.computeVertexNormals()
    } else {
      geometry.setAttribute("normal", VertexAttribute(normals.map(Float.init), itemSize: 3))
    }
    let flatUvs = uvs.isEmpty ? [Float](repeating: 0, count: vertexCount * 2) : uvs.map(Float.init)
    geometry.setAttribute("uv", VertexAttribute(flatUvs, itemSize: 2))
    if !colors.isEmpty { geometry.setAttribute("color", VertexAttribute(colors.map(Float.init), itemSize: 3)) }
    return geometry
  }
}

func createPlane(width: Double, height: Double, columns: Int = 1, rows: Int = 1) -> Geometry {
  var arrays = MeshArrays()
  for row in 0...rows {
    for column in 0...columns {
      let across = Double(column) / Double(columns)
      let down = Double(row) / Double(rows)
      arrays.positions += [(across - 0.5) * width, (0.5 - down) * height, 0]
      arrays.normals += [0, 0, 1]
      arrays.uvs += [across, 1 - down]
      if row == rows || column == columns { continue }
      let corner = row * (columns + 1) + column
      let below = corner + columns + 1
      arrays.indices += [corner, below, corner + 1, below, below + 1, corner + 1]
    }
  }
  return arrays.geometry()
}

func createBox(_ width: Double, _ height: Double, _ depth: Double) -> Geometry {
  let quarter = Double.pi / 2
  let sides = [0, 1, 2, 3].map { turn in
    let isEnd = turn % 2 == 1
    return createPlane(width: isEnd ? depth : width, height: height).translate(0, 0, (isEnd ? width : depth) / 2).rotateY(Double(turn) * quarter)
  }
  let caps = [-quarter, quarter].map { createPlane(width: width, height: depth).translate(0, 0, height / 2).rotateX($0) }
  return mergeGeometries(sides + caps)
}

func createCylinder(top: Double, bottom: Double, height: Double, sides: Int, isOpen: Bool = false) -> Geometry {
  var arrays = MeshArrays()
  let slope = (bottom - top) / height
  for side in 0...sides {
    let angle = Double(side) / Double(sides) * .pi * 2
    let normal = Vector3(sin(angle), slope, cos(angle)).normalized
    for (radius, y) in [(top, height / 2), (bottom, -height / 2)] {
      arrays.positions += [sin(angle) * radius, y, cos(angle) * radius]
      arrays.normals += [normal.x, normal.y, normal.z]
      arrays.uvs += [Double(side) / Double(sides), y > 0 ? 1 : 0]
    }
    if side == sides { continue }
    let base = side * 2
    arrays.indices += [base, base + 1, base + 2, base + 1, base + 3, base + 2]
  }
  if isOpen { return arrays.geometry() }

  for (radius, end) in [(top, 1.0), (bottom, -1.0)] {
    let hub = arrays.vertexCount
    arrays.positions += [0, end * height / 2, 0]
    arrays.normals += [0, end, 0]
    arrays.uvs += [0.5, 0.5]
    for side in 0...sides {
      let angle = Double(side) / Double(sides) * .pi * 2
      arrays.positions += [sin(angle) * radius, end * height / 2, cos(angle) * radius]
      arrays.normals += [0, end, 0]
      arrays.uvs += [0.5 + cos(angle) / 2, 0.5 + sin(angle) / 2]
      if side == sides { continue }
      let rim = hub + 1 + side
      arrays.indices += [hub, end > 0 ? rim : rim + 1, end > 0 ? rim + 1 : rim]
    }
  }
  return arrays.geometry()
}

func createFlatTube(path: [Vector3], radius: Double, sides: Int) -> Geometry {
  var arrays = MeshArrays()
  let outOfPlane = Vector3(0, 0, -1)
  for (step, point) in path.enumerated() {
    let tangent = (path[min(path.count - 1, step + 1)] - path[max(0, step - 1)]).normalized
    let inPlane = tangent.cross(outOfPlane)
    for side in 0...sides {
      let angle = Double(side) / Double(sides) * .pi * 2
      let normal = outOfPlane * -cos(angle) + inPlane * sin(angle)
      let vertex = point + normal * radius
      arrays.positions += [vertex.x, vertex.y, vertex.z]
      arrays.normals += [normal.x, normal.y, normal.z]
      arrays.uvs += [Double(step) / Double(path.count - 1), Double(side) / Double(sides)]
      if step == path.count - 1 || side == sides { continue }
      let corner = step * (sides + 1) + side
      let ahead = corner + sides + 1
      arrays.indices += [corner, ahead, corner + 1, corner + 1, ahead, ahead + 1]
    }
  }
  return arrays.geometry()
}

typealias Outline = [SIMD2<Double>]

private func turnOf(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ c: SIMD2<Double>) -> Double {
  (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
}

private func isEar(_ place: Int, _ remaining: [Int], _ outline: Outline) -> Bool {
  let current = remaining[place]
  let before = remaining[(place + remaining.count - 1) % remaining.count]
  let after = remaining[(place + 1) % remaining.count]
  let (a, b, c) = (outline[before], outline[current], outline[after])
  if turnOf(a, b, c) <= 0 { return false }
  return !remaining.contains { other in
    if other == before || other == current || other == after { return false }
    let point = outline[other]
    return turnOf(a, b, point) >= 0 && turnOf(b, c, point) >= 0 && turnOf(c, a, point) >= 0
  }
}

private func triangulate(_ outline: Outline) -> [(Int, Int, Int)] {
  var remaining = Array(outline.indices)
  var triangles: [(Int, Int, Int)] = []
  while remaining.count > 3 {
    let place = remaining.indices.first { isEar($0, remaining, outline) } ?? 0
    let before = remaining[(place + remaining.count - 1) % remaining.count]
    let after = remaining[(place + 1) % remaining.count]
    triangles.append((before, remaining[place], after))
    remaining.remove(at: place)
  }
  triangles.append((remaining[0], remaining[1], remaining[2]))
  return triangles
}

func extrude(_ shape: Outline, depth: Double, steps: Int, bevelSize: Double, bevelDepth: Double, bevelOffset: Double) -> Geometry {
  let area = shape.indices.reduce(0.0) { sum, index in
    let next = shape[(index + 1) % shape.count]
    return sum + shape[index].x * next.y - next.x * shape[index].y
  }
  let outline = area > 0 ? shape : shape.reversed()
  let outward: Outline = outline.indices.map { index in
    let point = outline[index]
    let before = outline[(index + outline.count - 1) % outline.count]
    let after = outline[(index + 1) % outline.count]
    let (into, out) = (point - before, after - point)
    let inLength = hypot(into.x, into.y)
    let outLength = hypot(out.x, out.y)
    let a = SIMD2(into.y / inLength, -into.x / inLength)
    let b = SIMD2(out.y / outLength, -out.x / outLength)
    let spread = max(0.5, 1 + a.x * b.x + a.y * b.y)
    return (a + b) / spread
  }

  let bevel = bevelSize > 0 ? (0..<5).map { Double($0) / 5 * (.pi / 2) } : []
  let levels: [(z: Double, swell: Double)] =
    bevel.map { (-bevelDepth * cos($0), bevelSize * sin($0) + bevelOffset) }
    + (0...steps).map { (Double($0) / Double(steps) * depth, bevelSize + bevelOffset) }
    + bevel.reversed().map { (depth + bevelDepth * cos($0), bevelSize * sin($0) + bevelOffset) }
  let layers = levels.map { level in
    outline.indices.map { index -> Vector3 in
      let point = outline[index] + outward[index] * level.swell
      return Vector3(point.x, point.y, level.z)
    }
  }

  var arrays = MeshArrays()
  func push(_ corners: Vector3...) { for corner in corners { arrays.positions += [corner.x, corner.y, corner.z] } }
  let last = layers[layers.count - 1]
  for (a, b, c) in triangulate(outline) {
    push(layers[0][c], layers[0][b], layers[0][a])
    push(last[a], last[b], last[c])
  }
  for layer in 0..<layers.count - 1 {
    for index in outline.indices {
      let next = (index + 1) % outline.count
      let (a, b) = (layers[layer][index], layers[layer][next])
      let (c, d) = (layers[layer + 1][next], layers[layer + 1][index])
      push(a, b, d, b, c, d)
    }
  }
  return arrays.geometry()
}

func mergeGeometries(_ parts: [Geometry]) -> Geometry {
  let flat = parts.map { $0.toNonIndexed() }
  let merged = Geometry()
  for (name, itemSize) in [("position", 3), ("normal", 3), ("uv", 2)] {
    var values: [Float] = []
    values.reserveCapacity(flat.reduce(0) { $0 + $1.attributes[name]!.array.count })
    for part in flat { values.append(contentsOf: part.attributes[name]!.array) }
    merged.setAttribute(name, VertexAttribute(values, itemSize: itemSize))
  }
  return merged
}

func creaseNormals(_ geometry: Geometry, _ creaseAngle: Double) -> Geometry {
  let flat = geometry.toNonIndexed()
  let position = flat.position
  let threshold = cos(creaseAngle)
  let keys = (0..<position.count).map { vertex -> SIMD3<Int> in
    let point = position.vector(vertex) * 1e4
    return SIMD3(Int(jsRound(point.x)), Int(jsRound(point.y)), Int(jsRound(point.z)))
  }
  var faces: [Vector3] = []
  var sharing: [SIMD3<Int>: [Vector3]] = [:]
  for vertex in stride(from: 0, to: position.count, by: 3) {
    let normal = faceNormal(position, (vertex, vertex + 1, vertex + 2)).normalized
    faces.append(normal)
    for corner in vertex..<vertex + 3 { sharing[keys[corner], default: []].append(normal) }
  }
  let normals = VertexAttribute([Float](repeating: 0, count: position.count * 3), itemSize: 3)
  for vertex in 0..<position.count {
    let face = faces[vertex / 3]
    let sum = sharing[keys[vertex]]!.reduce(Vector3()) { $1.dot(face) > threshold ? $0 + $1 : $0 }
    normals.set(vertex, sum.normalized)
  }
  return flat.setAttribute("normal", normals)
}
