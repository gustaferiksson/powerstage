import Foundation

/// Where the flat panels of a car lie: how far out its sides are, from where to where the roof reaches, and how high the bonnet and roof are.
struct CarPanels {
  let side: Double
  let roof: ClosedRange<Double>
  let belt: Double
  let gutter: Double
}

/// Patterns that are cut out of the same shapes in space on every panel, so that they run on over the edges of the car.
extension LiveryBrush {
  private func panels(_ body: CarPanels) -> [(outline: Outline, level: Double)] {
    switch view {
    case .left: [(box(-3, -3, 3, 3), body.side)]
    case .right: [(box(-3, -3, 3, 3), -body.side)]
    case .front: [(box(-3, -3, 3, 3), sheet.front - 0.1)]
    case .rear: [(box(-3, -3, 3, 3), sheet.rear + 0.1)]
    case .top: [
      (box(-3, -3, 3, body.roof.lowerBound), body.belt),
      (box(-3, body.roof.lowerBound, 3, body.roof.upperBound), body.gutter),
      (box(-3, body.roof.upperBound, 3, 3), body.belt),
    ]
    }
  }

  /// Where a point in space lies on this view, and how far it is from the panel at `level`.
  private func flatten(_ point: Vector3, level: Double) -> (place: SIMD2<Double>, distance: Double) {
    switch view {
    case .left, .right: ([point.z, point.y], point.x - level)
    case .front, .rear: ([point.x, point.y], point.z - level)
    case .top: ([point.x, point.z], point.y - level)
    }
  }

  private func scatter(_ step: Vector3, seed: Int) -> [Vector3] {
    let random = randomFrom(seed)
    var points: [Vector3] = []
    for x in stride(from: -1.0, through: 1, by: step.x) {
      for y in stride(from: -0.1, through: 1.5, by: step.y) {
        for z in stride(from: -2.6, through: 2.6, by: step.z) {
          points.append(Vector3(x + (random() - 0.5) * step.x, y + (random() - 0.5) * step.y, z + (random() - 0.5) * step.z))
        }
      }
    }
    return points
  }

  /// Splinter camouflage: every patch is the space nearest to one point.
  func paintSplinters(_ colors: [String], body: CarPanels) {
    let random = randomFrom(11)
    func square(_ cell: (place: SIMD2<Double>, distance: Double)) -> Double { (cell.place * cell.place).sum() + cell.distance * cell.distance }
    let cells = scatter(Vector3(0.55, 0.42, 0.62), seed: 5).map { (point: $0, color: colors[Int(random() * Double(colors.count))]) }
    for (outline, level) in panels(body) {
      let flat = cells.map { (cell: flatten($0.point, level: level), color: $0.color) }.filter { abs($0.cell.distance) < 0.45 }
      for (index, own) in flat.enumerated() {
        var patch = outline
        for (other, rival) in flat.enumerated() where other != index && !patch.isEmpty {
          patch = cutHalf(patch, toward: rival.cell.place - own.cell.place, limit: (square(rival.cell) - square(own.cell)) / 2)
        }
        // The thin line closes the hairline between two patches.
        if patch.count > 2 {
          fill(own.color, patch)
          line(own.color, patch + patch.prefix(2), width: 0.002)
        }
      }
    }
  }

  /// The swirls on a car that is not to be photographed yet: rings around points in space.
  func paintSwirls(dark: String, light: String, body: CarPanels) {
    let random = randomFrom(3)
    let balls = scatter(Vector3(0.5, 0.36, 0.36), seed: 8).map { (point: $0, radius: 0.2 + random() * 0.16) }
    for (outline, level) in panels(body) {
      paintInside(outline) {
        for ball in balls {
          let (place, distance) = flatten(ball.point, level: level)
          if place.y + ball.radius < outline[0].y || place.y - ball.radius > outline[2].y { continue }
          for (ring, radius) in stride(from: ball.radius, to: 0.02, by: -0.036).enumerated() where radius > abs(distance) {
            fill(ring % 2 == 0 ? dark : light, circle(place, (radius * radius - distance * distance).squareRoot()))
          }
        }
      }
    }
  }
}

/// The part of a convex outline where `toward` · point stays below the limit.
private func cutHalf(_ outline: Outline, toward: SIMD2<Double>, limit: Double) -> Outline {
  outline.indices.flatMap { index -> Outline in
    let (from, to) = (outline[index], outline[(index + 1) % outline.count])
    let (before, after) = (limit - (toward * from).sum(), limit - (toward * to).sum())
    let crossing = from + (to - from) * (before / (before - after))
    if before >= 0 { return after >= 0 ? [to] : [crossing] }
    return after >= 0 ? [crossing, to] : []
  }
}
