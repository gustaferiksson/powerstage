public enum CarId: String, CaseIterable, Codable, Sendable {
  case golf, volvo, escort, delta, impreza, yaris

  public var name: String {
    switch self {
    case .golf: "Volkswagen Golf GTI 16V"
    case .volvo: "Volvo 240 Turbo"
    case .escort: "Ford Escort RS1800"
    case .delta: "Lancia Delta HF Integrale 16V"
    case .impreza: "Subaru Impreza WRX"
    case .yaris: "Toyota GR Yaris Rally1"
    }
  }
}
