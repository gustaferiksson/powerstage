import Foundation

public struct PaceNote {
  public enum Kind { case left, right, crest, jump, chicaneLeft, chicaneRight, hairpinLeft, hairpinRight, finish }

  public let id: Int
  public let start: Double
  public let end: Double
  public let kind: Kind
  public let severity: Int
  public let isLong: Bool
}

private let LOOKAHEAD = 320.0
private let CORNER_RADII = [21.0, 31, 44, 62, 95]
private let FLAT_OUT_RADIUS = 400.0
private let LONG_CORNER = 62.0
private let HAIRPIN_TURN = 140.0 * .pi / 180
private let CREST_STEP = 6.0
private let CREST_BEND = 0.0055

private func findCrests(_ road: Road) -> [Double] {
  func elevationAt(_ arc: Double) -> Double { road.at(road.zAtArc(arc)).elevation }
  func bendAt(_ arc: Double) -> Double {
    (2 * elevationAt(arc) - elevationAt(arc - CREST_STEP) - elevationAt(arc + CREST_STEP)) / (CREST_STEP * CREST_STEP)
  }
  return stride(from: 60, to: road.finishArc, by: 2).filter { arc in
    if road.jumps.contains(where: { arc > $0.lip - $0.ramp - 10 && arc < $0.lip + $0.landing + 10 }) { return false }
    let bend = bendAt(arc)
    return bend > CREST_BEND && bend >= bendAt(arc - 2) && bend > bendAt(arc + 2)
  }
}

public struct PaceNotes {
  public let notes: [PaceNote]
  private let finish: PaceNote

  public init(_ road: Road) {
    let corners = road.bends.filter { $0.radius < FLAT_OUT_RADIUS }.map { bend in
      let turned = road.at(road.zAtArc(bend.end)).heading - road.at(road.zAtArc(bend.start)).heading
      if abs(turned) > HAIRPIN_TURN {
        return PaceNote(id: 0, start: bend.start, end: bend.end, kind: bend.sign > 0 ? .hairpinLeft : .hairpinRight, severity: 0, isLong: false)
      }
      return PaceNote(
        id: 0, start: bend.start, end: bend.end, kind: bend.sign > 0 ? .left : .right,
        severity: 1 + CORNER_RADII.filter { bend.radius >= $0 }.count, isLong: bend.end - bend.start > LONG_CORNER
      )
    }
    let crests = findCrests(road).map { PaceNote(id: 0, start: $0, end: $0, kind: .crest, severity: 0, isLong: false) }
    let jumps = road.jumps.map { PaceNote(id: 0, start: $0.lip, end: $0.lip, kind: .jump, severity: 0, isLong: false) }
    let chicanes = road.chicanes.map { chicane in
      PaceNote(
        id: 0, start: chicane.entry.start, end: chicane.exit.end, kind: chicane.entry.sign > 0 ? .chicaneLeft : .chicaneRight,
        severity: 0, isLong: false
      )
    }
    notes = (corners + crests + jumps + chicanes).sorted { $0.start < $1.start }.enumerated().map { index, note in
      PaceNote(id: index + 1, start: note.start, end: note.end, kind: note.kind, severity: note.severity, isLong: note.isLong)
    }
    finish = PaceNote(id: notes.count + 1, start: road.finishArc, end: road.finishArc, kind: .finish, severity: 0, isLong: false)
  }

  public func upcoming(_ arc: Double) -> [PaceNote] {
    (notes.filter { $0.start < finish.start } + [finish]).filter { $0.end > arc && $0.start < arc + LOOKAHEAD }
  }
}
