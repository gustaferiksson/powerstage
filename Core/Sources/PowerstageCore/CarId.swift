public enum CarId: String, CaseIterable, Codable, Sendable {
  case golf, volvo, escort, delta, impreza, quattro, yaris

  /// Every car once in six days. A new car stays out, because it would change the car of every day.
  private static let takingTurns: [CarId] = [.golf, .volvo, .escort, .delta, .impreza, .yaris]

  public static func daily(_ day: Int) -> CarId { takingTurns[day * 5 % takingTurns.count] }

  public var name: String {
    switch self {
    case .golf: "Volkswagen Golf GTI 16V"
    case .volvo: "Volvo 240 Turbo"
    case .escort: "Ford Escort RS1800"
    case .delta: "Lancia Delta HF Integrale 16V"
    case .impreza: "Subaru Impreza WRX"
    case .quattro: "Audi Sport Quattro S1"
    case .yaris: "Toyota GR Yaris Rally1"
    }
  }

  /// Number 0 is the look the car comes with.
  public var liveries: [Livery] {
    let names = switch self {
    case .golf: ["Blue Diagonal", "Yellow Slash", "Red Mountains", "Black and Gold"]
    case .volvo: ["Navy Diagonal", "Forest Green", "Mint Steps", "Snow Camouflage"]
    case .escort: ["Club Stripes", "Sunset Rays", "Racing Green", "Retro Works"]
    case .delta: ["White Classic", "Emerald Wave", "Purple Splash", "Solid Gold"]
    case .impreza: ["Blue Arrows", "Red Arrowhead", "Lime Lightning", "Northern Lights"]
    case .quattro: ["Works Bands", "Yellow Checkers", "Turquoise Sunrise", "Silver Slash"]
    case .yaris: ["Red Factory", "Electric Blue", "Orange Shards", "Test Camouflage"]
    }
    return names.enumerated().map { Livery(number: $0, name: $1) }
  }
}

public struct Livery: Equatable, Sendable {
  public let number: Int
  public let name: String
}
