import Foundation

private let SPACINGS = [16.0, 8, 4]
private let ROUNDS = 300
/// Room for half a car and the edge of the road.
private let MARGIN = 1.7
/// How much the line cares for the middle of the road where it is straight.
private let CENTRING = 2e-8

/// The line with the gentlest bends that stays on the road, in metres to the side of the middle.
struct DrivingLine {
  private let offsets: [Double]

  init(length: Double, _ row: (_ arc: Double) -> RoadRow) {
    var line = [0.0, 0]
    for spacing in SPACINGS {
      let count = Int(length / spacing) + 2
      let rows = (0..<count).map { row(Double($0) * spacing) }
      let curvatures = (0..<count).map { place in (-2...2).reduce(0) { $0 + row((Double(place) + Double($1) / 5) * spacing).curvature } / 5 }
      let coarse = line
      line = (0..<count).map { smoothly(coarse, Double($0) / 2) }
      relax(&line, curvatures, room: rows.map { max(0, $0.halfWidth - MARGIN) }, spacing: spacing)
    }
    offsets = line
  }

  func at(_ arc: Double) -> Double { smoothly(offsets, arc / SPACINGS.last!) }
}

private func relax(_ line: inout [Double], _ curvatures: [Double], room: [Double], spacing: Double) {
  let square = spacing * spacing
  let stiffness = 6 / (square * square) + CENTRING
  func bend(_ at: Int) -> Double { curvatures[at] + (line[at - 1] - 2 * line[at] + line[at + 1]) / square }
  for _ in 0..<ROUNDS {
    for index in 2..<max(2, line.count - 2) {
      let slope = (bend(index - 1) - 2 * bend(index) + bend(index + 1)) / square + CENTRING * line[index]
      line[index] = max(-room[index], min(room[index], line[index] - slope / stiffness))
    }
  }
}
