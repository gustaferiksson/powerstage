import Foundation

/// Reads a line of [at, value] points: straight between them, level beyond the ends.
func follow(_ line: Outline, _ at: Double) -> Double {
  guard let after = line.firstIndex(where: { $0.x > at }) else { return line[line.count - 1].y }
  if after == 0 { return line[0].y }
  let (from, to) = (line[after - 1], line[after])
  return from.y + (to.y - from.y) * (at - from.x) / (to.x - from.x)
}

func mirrorRows(_ rows: [[Vector3]]) -> [[Vector3]] {
  rows.map { row in row.reversed().map { Vector3(-$0.x, $0.y, $0.z) } }
}

/// A box with flat sides and soft edges, seen from the side, from above and in section.
/// A boxy car is two of these: the lower body and the glasshouse. All lines must be sorted by their first number.
struct Hull {
  /// Lower edge as [z, y].
  let bottom: Outline
  /// Upper edge of the sides as [z, y]: boot, belt line and bonnet, or the roof gutter.
  let top: Outline
  /// How much higher the middle is than that edge, as [z, rise].
  let crown: Outline
  /// Half the width as [z, x].
  let width: Outline
  /// Tumblehome and creases as [share of the height, how far inside the half width].
  let section: Outline
  /// Front in the middle of the car as [y, z]: nose or windscreen.
  let nose: Outline
  /// Rear in the middle of the car as [y, z].
  let tail: Outline
  /// How far the outer ends of the nose and tail lie behind their middle.
  var bow = (front: 0.04, rear: 0.03)
  /// Radius of the four corners, seen from above.
  var corner = (front: 0.07, rear: 0.07)
  /// Radius of the edge between the sides and the top.
  var edge = 0.02
  /// Moves the whole surface inwards, for glass and for things that must stay inside.
  var inset = 0.0
  /// The top is left open here, under the glasshouse: z range and share of the width.
  var opening: (z: ClosedRange<Double>, share: Double)?

  private struct Place {
    let point: SIMD2<Double>
    let normal: SIMD2<Double>
    let width: Double
  }

  private var ends: (front: Double, rear: Double) { (nose.map(\.y).max()!, tail.map(\.y).min()!) }

  /// The left half of the car from above, from the middle of the tail to the middle of the nose, as [x, z].
  private func plan() -> [Place] {
    let (front, rear) = ends
    func end(_ tip: Double, _ bow: Double, _ radius: Double, _ facing: Double) -> [Place] {
      let wide = follow(width, tip - facing * (bow + radius))
      let flat = wide - radius
      let turn = tip - facing * (bow * pow(flat / wide, 2) + radius)
      let arc = range(0, .pi / 2, 8).map { angle in
        Place(point: [flat + cos(angle) * radius, turn + facing * sin(angle) * radius], normal: [cos(angle), facing * sin(angle)], width: wide)
      }
      let face = range(flat, 0, 10).dropFirst().map { x in
        Place(point: [x, tip - facing * bow * pow(x / wide, 2)], normal: [0, facing], width: wide)
      }
      return arc + face
    }
    let (frontEnd, rearEnd) = (end(front, bow.front, corner.front, 1), end(rear, bow.rear, corner.rear, -1))
    let (from, to) = (rearEnd[0].point.y, frontEnd[0].point.y)
    let bends = (bottom + top + width + crown).map(\.x) + (opening.map { [$0.z.lowerBound, $0.z.upperBound] } ?? [])
    let even = range(from, to, Int((to - from) / 0.07)).dropFirst().dropLast().filter { z in !bends.contains { abs($0 - z) < 0.02 } }
    let stations = (even + Set(bends).filter { $0 > from + 0.005 && $0 < to - 0.005 }).sorted()
    let side = stations.map { z -> Place in
      let wide = follow(width, z)
      return Place(point: [wide, z], normal: [1, 0], width: wide)
    }
    return rearEnd.reversed() + side + frontEnd
  }

  /// Leans the ends: the nose and tail lines move the points near them, the middle of the car stays put.
  private func lean(_ z: Double, _ y: Double) -> Double {
    let (front, rear) = ends
    let hold = (front: nose.map(\.y).min()! - 0.12, rear: tail.map(\.y).max()! + 0.12)
    if z > hold.front { return hold.front + (z - hold.front) * (follow(nose, y) - hold.front) / (front - hold.front) }
    if z < hold.rear { return hold.rear + (z - hold.rear) * (follow(tail, y) - hold.rear) / (rear - hold.rear) }
    return z
  }

  private func surface(_ place: Place, share: Double, round: Double) -> Vector3 {
    let (low, high) = (follow(bottom, place.point.y), follow(top, place.point.y))
    let y = low + share * (high - edge - low) + edge * sin(round)
    let x = place.point.x * (place.width - follow(section, share)) / place.width
    let into = inset + edge * (1 - cos(round))
    return Vector3(x - place.normal.x * into, y - (round > 1.5 ? inset : 0), lean(place.point.y, y) - place.normal.y * into)
  }

  private func levels() -> [(share: Double, round: Double)] {
    let bends = section.map(\.x)
    let even = range(0, 1, 10).filter { share in !bends.contains { abs($0 - share) < 0.04 } }
    return (even + bends).sorted().map { ($0, 0) } + range(0, .pi / 2, 5).dropFirst().map { (1, $0) }
  }

  private func buildSides() -> (geometry: Geometry, views: [LiveryView]) {
    let half = plan()
    let rows = levels().reversed().map { level -> [Vector3] in
      let left = half.map { surface($0, share: level.share, round: level.round) }
      return left + left.dropLast().reversed().map { Vector3(-$0.x, $0.y, $0.z) }
    }
    let seen = zip(half, half.dropFirst()).map { from, to -> LiveryView in
      let normal = from.normal + to.normal
      return abs(normal.x) > abs(normal.y) ? .left : normal.y > 0 ? .front : .rear
    }
    let around = seen + seen.reversed().map { $0 == .left ? .right : $0 }
    return (createGrid(rows), (1..<rows.count).flatMap { _ in around })
  }

  private func buildTop() -> Geometry {
    let half = plan().filter { $0.point.x > 0.001 }
    let share = opening?.share ?? 0.8
    let (band, middle) = (range(1, share, 3), range(share, -share, 12))
    let edges = half.map { (place: $0, edge: surface($0, share: 1, round: .pi / 2)) }
    func rows(_ across: [Double], _ part: ArraySlice<(place: Place, edge: Vector3)>) -> [[Vector3]] {
      part.map { place, edge in
        let rise = follow(crown, place.point.y) * place.point.x / place.width
        return across.map { Vector3(edge.x * $0, edge.y + rise * (1 - $0 * $0), edge.z) }
      }
    }
    let bands = [rows(band, edges[...]), rows(band.reversed().map { -$0 }, edges[...])]
    guard let opening else { return mergeGeometries((bands + [rows(middle, edges[...])]).map(createGrid)) }
    let behind = edges.lastIndex { $0.place.point.y <= opening.z.lowerBound }!
    let ahead = edges.firstIndex { $0.place.point.y >= opening.z.upperBound }!
    let decks = [edges[...behind], edges[ahead...]].filter { $0.count > 1 }.map { rows(middle, $0) }
    return mergeGeometries((bands + decks).map(createGrid))
  }

  /// The sides, nose, tail and top in one piece, painted with the livery. The sides are seen from left and right, the top from above.
  func build(_ sheet: LiverySheet) -> Geometry {
    let sides = buildSides()
    let geometry = creaseNormals(mergeGeometries([sides.geometry, buildTop()]), 0.45)
    return sheet.project(geometry) { $0 < sides.views.count ? sides.views[$0] : .top }
  }

  /// All the windows in one piece, just inside the surface. Cut the panes out of the livery to see them.
  func buildGlass() -> Geometry { shrunk(by: 0.012).buildSides().geometry }

  func shrunk(by distance: Double) -> Hull {
    var hull = self
    hull.inset += distance
    return hull
  }

  // MARK: Points on the surface, for whatever sits on the body

  private func share(_ y: Double, _ z: Double) -> Double {
    let (low, high) = (follow(bottom, z), follow(top, z))
    return min(1, max(0, (y - low) / (high - edge - low)))
  }

  /// On the left side.
  func flank(_ y: Double, _ z: Double) -> Vector3 { Vector3(follow(width, z) - follow(section, share(y, z)) - inset, y, z) }

  /// On the nose or windscreen, x to the left of the middle or negative to the right.
  func front(_ x: Double, _ y: Double) -> Vector3 { face(x, y, tip: ends.front, bow: bow.front, radius: corner.front, facing: 1) }

  func rear(_ x: Double, _ y: Double) -> Vector3 { face(x, y, tip: ends.rear, bow: bow.rear, radius: corner.rear, facing: -1) }

  private func face(_ x: Double, _ y: Double, tip: Double, bow: Double, radius: Double, facing: Double) -> Vector3 {
    let wide = follow(width, tip - facing * (bow + radius))
    let flat = wide - radius
    let beyond = min(radius, max(0, abs(x) - flat))
    let back = bow * pow(min(abs(x), flat) / wide, 2) + radius - (radius * radius - beyond * beyond).squareRoot()
    return Vector3(x, y, lean(tip - facing * back, y) - facing * inset)
  }

  /// The left front or rear corner at a height, where a windscreen pillar runs.
  func pillar(_ y: Double, isFront: Bool) -> Vector3 {
    let (tip, bow, radius, facing) = isFront ? (ends.front, bow.front, corner.front, 1.0) : (ends.rear, bow.rear, corner.rear, -1.0)
    let wide = follow(width, tip - facing * (bow + radius))
    let bend = radius * (1 - 0.5.squareRoot())
    let nominal = tip - facing * (bow * pow((wide - radius) / wide, 2) + bend)
    let slack = inset * 0.5.squareRoot()
    let inside = follow(section, share(y, nominal))
    return Vector3((wide - bend) * (wide - inside) / wide - slack, y, lean(nominal, y) - facing * slack)
  }

  /// A bumper or moulding around the front or rear, back to the given z. The profile is [out from the body, y], listed from the top down.
  func wrap(_ profile: Outline, isFront: Bool, to end: Double) -> Geometry {
    let middle = profile.map(\.y).reduce(0, +) / Double(profile.count)
    let part = plan().filter { isFront ? $0.point.y >= end : $0.point.y <= end }
    let half = isFront ? part : part.reversed()
    let left = half.map { place -> [Vector3] in
      let base = surface(place, share: share(middle, place.point.y), round: 0)
      return profile.map { Vector3(base.x + place.normal.x * $0.x, $0.y, base.z + place.normal.y * $0.x) }
    }
    let closed = [left[0].map { Vector3($0.x - 0.06, $0.y, $0.z) }] + left
    let path = closed + closed.dropLast().reversed().map { row in row.map { Vector3(-$0.x, $0.y, $0.z) } }
    let rows = profile.indices.map { level in path.map { $0[level] } }
    return creaseNormals(createGrid(isFront ? rows : rows.map { $0.reversed() }), 0.5)
  }

  /// A wheel arch lip on both sides: it stands out from the body by `out` and fades into it over `spread`.
  func arch(z: Double, y: Double, radius: Double, out: Double, spread: Double, sheet: LiverySheet) -> Geometry {
    let profile: Outline = [[radius + spread, 0.001], [radius + spread * 0.55, out * 0.85], [radius + min(0.02, spread * 0.3), out], [radius + 0.004, out * 0.96], [radius, out * 0.8], [radius, -0.07]]
    let floor = follow(bottom, z)
    let start = max(-0.6, asin(max(-1, (floor - y) / radius)))
    let rows = range(start, .pi - start, 40).map { angle in
      profile.map { point -> Vector3 in
        let (across, up) = (z + cos(angle) * point.x, y + sin(angle) * point.x)
        return Vector3(flank(max(floor, up), across).x + point.y, up, across)
      }
    }
    let quads = (rows.count - 1) * (profile.count - 1)
    return sheet.project(creaseNormals(mergeGeometries([createGrid(rows), createGrid(mirrorRows(rows))]), 0.6)) { $0 < quads ? .left : .right }
  }
}
