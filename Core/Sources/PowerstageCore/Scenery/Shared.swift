import Foundation

struct Site {
  let road: Road
  let index: Int
  let startZ: Double
  let endZ: Double
  let originX: Double
  let originZ: Double

  init(_ road: Road, _ index: Int) {
    self.road = road
    self.index = index
    startZ = Double(index) * CHUNK_LENGTH
    endZ = startZ + CHUNK_LENGTH
    let start = road.at(startZ)
    (originX, originZ) = (start.x, start.z)
  }

  func placeAt(_ z: Double, _ offset: Double) -> Vector3 {
    let place = road.place(road.at(z).arc, offset)
    return Vector3(place.x - originX, road.heightAt(place.x, place.z), place.z - originZ)
  }

  func settleAt(_ z: Double, _ offset: Double, _ yaw: Double) -> Matrix4 {
    let middle = placeAt(z, offset)
    let (x, z) = (middle.x + originX, middle.z + originZ)
    let slopeX = road.heightAt(x + 1.6, z) - road.heightAt(x - 1.6, z)
    let slopeZ = road.heightAt(x, z + 1.6) - road.heightAt(x, z - 1.6)
    let up = Vector3(0, 1, 0)
    let tilt = Quaternion(from: up, to: Vector3(-slopeX / 3.2, 1, -slopeZ / 3.2).normalized)
    return Matrix4(position: middle, rotation: Quaternion(axis: up, angle: yaw).premultiplied(by: tilt), scale: .one)
  }

  /// Whether people can stand beside the road there. Only a mountain road has places where they cannot.
  func isLevel(_ z: Double, _ side: Double) -> Bool {
    if road.ground == nil { return true }
    let row = road.at(z)
    return !road.isRailed(row.arc, side) && abs(placeAt(z, side * (row.halfWidth + 5)).y - row.elevation) < 1.6
  }

  func clearance(_ point: Vector3) -> Double {
    let place = road.locate(point.x + originX, point.z + originZ)
    return road.isOpenGround(place) ? 0 : place.distance - place.row.halfWidth
  }

  func forestDensity(_ z: Double, _ offset: Double) -> Double {
    let place = road.place(road.at(z).arc, offset)
    return road.forestDensity(road.locate(place.x, place.z), place.x, place.z)
  }
}

func paintTexture(width: Int, height: Int, isSrgb: Bool, repeats: SIMD2<Float> = SIMD2(1, 1), paint: (Canvas) -> Void) -> Texture {
  let canvas = Canvas(width: width, height: height)
  paint(canvas)
  return Texture(canvas.image, TextureOptions(isSrgb: isSrgb, isRepeating: true, anisotropy: 8, repeats: repeats))
}

func paintRoughGrain() -> Texture {
  let random = randomFrom(77)
  let rgba = (0..<256 * 256).flatMap { pixel -> [UInt8] in
    let angleX = Double(pixel % 256) / 128 * .pi
    let angleY = Double(pixel / 256) / 128 * .pi
    let soft = noise(cos(angleX) * 3 + sin(angleY) * 2, sin(angleX) * 3 + cos(angleY) * 2)
    let value = UInt8(max(0, min(255, 128 + soft * 60 + (random() - 0.5) * 36)).rounded(.toNearestOrEven))
    return [value, value, value, 255]
  }
  return Texture(imageFrom(rgba: rgba, width: 256, height: 256), TextureOptions(isRepeating: true, anisotropy: 8))
}

func projectMetreUvs(_ geometry: Geometry) -> Geometry {
  let (position, normal) = (geometry.position, geometry.normal)
  let uvs = (0..<position.count).flatMap { vertex -> [Float] in
    let (point, facing) = (position.vector(vertex), normal.vector(vertex))
    return [Float(abs(facing.x) > 0.7 ? point.z : point.x), Float(abs(facing.y) > 0.35 ? point.z : point.y)]
  }
  return geometry.setAttribute("uv", VertexAttribute(uvs, itemSize: 2))
}
