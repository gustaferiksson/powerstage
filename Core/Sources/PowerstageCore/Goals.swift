import Foundation

/// What a sponsor pays for at the end of a rally.
public enum Goal: Codable, Hashable, Sendable {
  case place(Int), beat(Int), stageWins(Int), lightDamage, noRestarts

  public var text: String {
    switch self {
    case .place(1): "Win the rally"
    case .place(let place): "Finish in the top \(place)"
    case .beat(let rival): "Finish ahead of \(RIVALS[rival].name)"
    case .stageWins(1): "Win a stage"
    case .stageWins(let count): "Win \(count) stages"
    case .lightDamage: "Take less than \(Int(LIGHT_DAMAGE * 100)) % damage"
    case .noRestarts: "Never restart a stage"
    }
  }

  var isSound: Bool {
    switch self {
    case .place(let place): (1...RIVALS.count + 1).contains(place)
    case .beat(let rival): RIVALS.indices.contains(rival)
    case .stageWins(let count): (1...10).contains(count)
    case .lightDamage, .noRestarts: true
    }
  }
}

public struct Deal: Codable, Hashable, Sendable {
  public let sponsor: String
  public let goal: Goal
  public let reward: Int
}

/// The share of the car that may be worn away in a rally, repaired or not.
let LIGHT_DAMAGE = 0.12
private let SPONSORS = ["Norrlys Oil", "Kvarn Timber", "Meridian Lamps", "Halden Brakes", "Polar Fuel", "Tarn Tools", "Vinter Gloves", "Ostra Radio"]

/// A safe, a fair and a bold deal. The same rally of the same season always has the same three.
func deals(for season: Season, rally: Int, seed: Int32, payRate: Double) -> [Deal] {
  let random = randomFrom(Int(seed) + season.number * 6029 + rally * 389)
  let first = Int(random() * Double(SPONSORS.count))
  let safe: [Goal] = [.lightDamage, .noRestarts]
  let fair: [Goal] = [.place(4), .place(3), .beat(3), .beat(4)]
  let bold: [Goal] = [.place(1), .beat(0), .beat(1), .stageWins(2)]
  return [(safe, 0.1), (fair, 0.2), (bold, 0.35)].enumerated().map { index, offer in
    Deal(
      sponsor: SPONSORS[(first + index * 3) % SPONSORS.count], goal: offer.0[Int(random() * Double(offer.0.count))],
      reward: Int(Double(season.prize(position: 1)) * offer.1 * payRate / 50) * 50)
  }
}
