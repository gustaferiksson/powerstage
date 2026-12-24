import CoreGraphics
import Foundation

let SIDES = [1.0, -1.0]

func paintHoneycomb() -> Texture {
  let canvas = Canvas(width: 1024, height: 512)
  canvas.fillStyle = "#030304"
  canvas.fillRect(0, 0, 1024, 512)
  canvas.strokeStyle = "#4a4e55"
  canvas.lineWidth = 3
  for row in 0..<34 {
    for column in 0..<58 {
      let x = Double(column * 18 + (row % 2) * 9)
      let y = Double(row) * 15.6
      canvas.beginPath()
      for corner in 0...6 {
        let angle = Double(corner) * .pi / 3
        canvas.lineTo(x + sin(angle) * 10, y + cos(angle) * 10)
      }
      canvas.stroke()
    }
  }
  return Texture(canvas.image, TextureOptions(isSrgb: true, anisotropy: 8))
}

func createBlade(front: Double, rear: Double, y: Double, rise: Double, span: Double, drop: Double) -> Geometry {
  let chord = front - rear
  let section: Outline = [[0, 0], [0.04, 0.016], [0.3, 0.022], [0.7, rise * 0.55 + 0.012], [1, rise + 0.004], [1, rise - 0.004], [0.7, rise * 0.5 - 0.006], [0.3, -0.014], [0.04, -0.012], [0, 0]]
  let corner = 0.13
  return createGrid((0...40).map { step in
    let across = Double(step) / 40 * 2 - 1
    let excess = max(0, abs(across) * span - (span - corner))
    let bend = excess / corner
    let dip = -drop * (1 - max(0, 1 - bend * bend).squareRoot())
    return section.map { Vector3(across * span, y + dip + $0.y, front - $0.x * chord) }
  })
}

func createArchLiner(z: Double, y: Double, radius: Double, side: Double, reach: ClosedRange<Double>) -> Geometry {
  createGrid((0..<25).map { step in
    let angle = -0.35 + Double(step) / 24 * (.pi + 0.7)
    return [reach.lowerBound, reach.upperBound].map { Vector3(side * $0, y + sin(angle) * radius * 1.01, z + cos(angle) * radius * 1.01) }
  })
}

/// Housing of a door mirror with an arm that ends at `root`, which must lie on the door. Use the middle of the housing's rear for Cabin.mirrors.
func createMirror(at middle: Vector3, root: Vector3, size: (width: Double, height: Double, depth: Double)) -> Geometry {
  let (half, tall) = (size.width / 2, size.height / 2)
  let face: Outline = [[-half, -tall], [half, -tall], [half, tall * 0.6], [half * 0.7, tall], [-half, tall]]
  let housing = createPlate(face.map { SIMD2(middle.x < 0 ? -$0.x : $0.x, $0.y) }, depth: size.depth, bevel: 0.01).translate(middle.x, middle.y, middle.z)
  let arm = middle + Vector3(0, -tall * 0.5, size.depth * 0.5)
  return mergeGeometries([housing, createTube([root, root.lerp(arm, 0.5), arm], 0.013)])
}

/// Four flaps behind the wheels, down to `clearance` above the road.
func createMudFlaps(axles: (front: Double, rear: Double), halfTrack: Double, wheelRadius: Double, width: Double, top: Double, clearance: Double = 0.07) -> Geometry {
  let height = top - clearance
  return mergeGeometries([axles.front, axles.rear].flatMap { axle in
    SIDES.map { createBox(width, height, 0.008).rotateX(0.06).translate($0 * halfTrack, clearance + height / 2, axle - wheelRadius - 0.075) }
  })
}

/// Tyre, arch and cabin linings that stop you from seeing through the car. `body` is the lower hull.
func createLinings(_ body: Hull, arches: [(z: Double, y: Double, radius: Double)], floor: Double, firewall: Double, bulkhead: Double, seatEye: Vector3) -> [Geometry] {
  let liners = arches.flatMap { arch in
    let reach = 0.5...(body.flank(arch.y + arch.radius, arch.z).x - 0.015)
    return SIDES.flatMap { side in
      [
        createArchLiner(z: arch.z, y: arch.y, radius: arch.radius, side: side, reach: reach),
        createBox(0.02, 0.62, arch.radius * 2 + 0.02).translate(side * 0.5, arch.y + 0.11, arch.z),
      ]
    }
  }
  let half = body.flank(0.5, 0).x - 0.05
  let belt = follow(body.top, firewall) - 0.04
  let seat: Outline = [[-0.02, 0.02], [0, 0.2], [-0.34, 0.16], [-0.52, 0.84], [-0.64, 0.84], [-0.52, 0.02]]
  let seats = SIDES.map { side in
    createSidePanel(seat.map { SIMD2($0.x + seatEye.z + 0.24, $0.y + floor) }, x: side * seatEye.x, width: 0.46, bevel: 0.03)
  }
  return liners + seats + [
    createBox(half * 2, 0.03, firewall - bulkhead).translate(0, floor, (firewall + bulkhead) / 2),
    createBox(half * 2, belt - floor, 0.03).translate(0, (belt + floor) / 2, firewall),
    createBox(half * 2, belt - floor, 0.03).translate(0, (belt + floor) / 2, bulkhead),
    createBox(half * 1.94, 0.16, 0.34).translate(0, belt - 0.07, firewall - 0.17),
  ]
}

/// A roll cage that follows the glasshouse from the inside, so it cannot reach the roof or the glass.
func createCage(_ glasshouse: Hull, floor: Double, hoop: Double) -> Geometry {
  let inside = glasshouse.shrunk(by: 0.05)
  let roof = { (z: Double) in follow(glasshouse.top, z) - 0.055 }
  let belt = { (z: Double) in follow(glasshouse.bottom, z) }
  func sidePoint(_ y: Double, _ z: Double, _ side: Double) -> Vector3 {
    let point = inside.flank(y, z)
    return Vector3(point.x * side, y, z)
  }
  func pillar(_ share: Double, isFront: Bool, _ side: Double) -> Vector3 {
    let z = isFront ? glasshouse.nose.map(\.y).min()! : glasshouse.tail.map(\.y).max()!
    let point = inside.pillar(belt(z) + share * (roof(z) - belt(z)), isFront: isFront)
    return Vector3(point.x * side, point.y, point.z)
  }
  func bar(_ points: Vector3...) -> Geometry { mergeGeometries(zip(points, points.dropFirst()).map { createTube([$0, $1], 0.019) }) }
  let bars = SIDES.flatMap { side -> [Geometry] in
    let foot = pillar(0.05, isFront: true, side)
    let (front, rear) = (pillar(1, isFront: true, side), pillar(1, isFront: false, side))
    let top = sidePoint(roof(hoop), hoop, side)
    let waist = sidePoint(belt(hoop) + 0.05, hoop, side)
    return [
      bar(Vector3(foot.x, floor, foot.z - 0.02), foot, front, top, rear, pillar(0.05, isFront: false, side)),
      bar(Vector3(waist.x, floor, hoop), waist, top),
      bar(top, Vector3(-waist.x, floor + 0.3, hoop)),
    ]
  }
  let across = [(true, 1.0), (false, 1.0)].map { isFront, share in bar(pillar(share, isFront: isFront, 1), pillar(share, isFront: isFront, -1)) }
  return mergeGeometries(bars + across + [bar(sidePoint(roof(hoop), hoop, 1), sidePoint(roof(hoop), hoop, -1))])
}
