public struct Rally: Sendable {
  public let name: String
  public let courses: [Course]
}

public struct Season: Sendable {
  public let number: Int
  public let name: String
  /// The class: the cars that may enter.
  public let cars: [CarId]
  public let rallies: [Rally]
  /// What the money of the first season is multiplied by.
  let wealth: Double
  /// How much slower the best rival is than a good drive in a standard car of the class, in the first rally.
  let rivalPace: Double

  /// The rivals improve their cars too.
  func rivalPace(in rally: Int) -> Double { rivalPace * (1 - 0.007 * Double(rally)) }

  public static let all = [
    Season(
      number: 1, name: "Club Series", cars: [.golf],
      rallies: [
        Rally(name: "Frostwood Rally", courses: [half(.snow), half(.frost), night(half(.snow))]),
        Rally(name: "Copper Dunes Rally", courses: [half(.sand), night(half(.sand)), full(.sand)]),
        Rally(name: "High Pass Rally", courses: [half(.tarmac), half(.pasture), full(.tarmac)]),
      ],
      wealth: 1, rivalPace: 1.02),
    Season(
      number: 2, name: "National Series", cars: [.volvo, .escort],
      rallies: [
        Rally(name: "Silver Birch Rally", courses: [half(.ouninpohja), night(half(.ouninpohja)), full(.ouninpohja)]),
        Rally(name: "Serpentine Rally", courses: [half(.tarmac), full(.pasture), half(.turini)]),
        Rally(name: "Red Mesa Rally", courses: [half(.sand), full(.sand), night(half(.sand)), night(full(.sand))]),
      ],
      wealth: 2.4, rivalPace: 1.01),
    Season(
      number: 3, name: "Continental Series", cars: [.delta, .impreza],
      rallies: [
        Rally(name: "Northern Lights Rally", courses: [full(.vargasen), full(.frost), night(half(.vargasen)), full(.snow)]),
        Rally(name: "Eagle Pass Rally", courses: [full(.pasture), half(.turini), night(half(.tarmac))]),
        Rally(name: "Thousand Dunes Rally", courses: [full(.sand), night(half(.sand)), half(.sand), night(full(.sand))]),
      ],
      wealth: 4.8, rivalPace: 1.005),
    Season(
      number: 4, name: "World Series", cars: [.yaris, .quattro],
      rallies: [
        Rally(name: "Winter Crown Rally", courses: [full(.snow), night(full(.frost)), full(.vargasen)]),
        Rally(name: "Golden Sands Rally", courses: [half(.sand), night(full(.sand)), night(half(.sand)), full(.sand)]),
        Rally(name: "Three Summits Rally", courses: [full(.tarmac), night(full(.pasture)), half(.tarmac), full(.turini)]),
        Rally(name: "Powerstage Finale", courses: [full(.ouninpohja), half(.ouninpohja), night(half(.ouninpohja)), night(full(.ouninpohja))]),
      ],
      wealth: 8, rivalPace: 0.995),
  ]
}

private func half(_ stage: StageId) -> Course { Course(stage: stage, length: .half) }
private func full(_ stage: StageId) -> Course { Course(stage: stage, length: .full) }
private func night(_ course: Course) -> Course { Course(stage: course.stage, length: course.length, isNight: true) }

let POINTS = [10, 8, 6, 5, 4, 3, 2, 1]
private let RALLY_PRIZES = [6000.0, 5000, 4200, 3500, 2900, 2400, 2000, 1600]
private let SEASON_PRIZES = [9000.0, 7000, 5500, 2000, 1600, 1300, 1000, 800]
private let STAGE_WIN = 250.0

extension Season {
  public func prize(position: Int) -> Int { Int(RALLY_PRIZES[position - 1] * wealth) }
  public func bonus(position: Int) -> Int { Int(SEASON_PRIZES[position - 1] * wealth) }
  public var stageWin: Int { Int(STAGE_WIN * wealth) }
}

extension CarId {
  public var price: Int {
    switch self {
    case .golf: 0
    case .volvo: 14000
    case .escort: 16000
    case .delta: 34000
    case .impreza: 39000
    case .quattro: 56000
    case .yaris: 78000
    }
  }

  /// What parts and repairs cost, in shares of what they cost for the Golf.
  var upkeep: Double {
    switch self {
    case .golf: 1
    case .volvo, .escort: 2
    case .delta, .impreza: 4
    case .quattro: 5.5
    case .yaris: 7
    }
  }
}

private let LEVEL_PRICES = [1, 1.8, 3]

extension Component {
  /// The price of the next level after `level`, nil when there is none.
  public func price(after level: Int, for car: CarId) -> Int? {
    if level >= Component.maxLevel { return nil }
    let base: Double = switch self {
    case .clutch: 500
    case .exhaust: 600
    case .brakes: 700
    case .dampers, .engineComputer: 800
    case .tyres, .camshaft: 900
    case .gearbox: 1000
    case .pistons, .differential: 1100
    case .weight: 1200
    case .turbo: 1400
    }
    return Int((base * LEVEL_PRICES[level] * car.upkeep / 50).rounded()) * 50
  }
}
