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
  /// How much slower the best rival is than a good drive in a standard car of the class.
  let rivalPace: Double

  public static let all = [
    Season(
      number: 1, name: "Club Series", cars: [.golf],
      rallies: [
        Rally(name: "Frostwood Rally", courses: [half(.snow), half(.vargasen), half(.tarmac)]),
        Rally(name: "Copper Dunes Rally", courses: [half(.sand), half(.ouninpohja), full(.sand)]),
        Rally(name: "High Pass Rally", courses: [half(.tarmac), night(full(.snow)), full(.tarmac)]),
      ],
      wealth: 1, rivalPace: 1.01),
    Season(
      number: 2, name: "National Series", cars: [.volvo, .escort],
      rallies: [
        Rally(name: "Silver Birch Rally", courses: [half(.ouninpohja), night(half(.snow)), full(.ouninpohja)]),
        Rally(name: "Serpentine Rally", courses: [half(.tarmac), half(.sand), full(.tarmac)]),
        Rally(name: "Red Mesa Rally", courses: [half(.sand), half(.vargasen), night(full(.sand)), half(.tarmac)]),
      ],
      wealth: 2.6, rivalPace: 1.005),
    Season(
      number: 3, name: "Continental Series", cars: [.delta, .impreza],
      rallies: [
        Rally(name: "Northern Lights Rally", courses: [full(.vargasen), half(.ouninpohja), night(half(.snow)), full(.snow)]),
        Rally(name: "Eagle Pass Rally", courses: [full(.tarmac), half(.snow), half(.turini)]),
        Rally(name: "Thousand Dunes Rally", courses: [full(.sand), night(half(.tarmac)), half(.sand), full(.snow)]),
      ],
      wealth: 5.2, rivalPace: 0.995),
    Season(
      number: 4, name: "World Series", cars: [.yaris],
      rallies: [
        Rally(name: "Winter Crown Rally", courses: [full(.snow), night(full(.vargasen)), full(.tarmac)]),
        Rally(name: "Golden Sands Rally", courses: [half(.sand), night(full(.sand)), half(.tarmac), full(.snow)]),
        Rally(name: "Three Summits Rally", courses: [full(.tarmac), full(.ouninpohja), full(.snow), half(.turini)]),
        Rally(name: "Powerstage Finale", courses: [full(.ouninpohja), full(.sand), night(full(.vargasen)), night(full(.turini))]),
      ],
      wealth: 9, rivalPace: 0.985),
  ]
}

private func half(_ stage: StageId) -> Course { Course(stage: stage, length: .half) }
private func full(_ stage: StageId) -> Course { Course(stage: stage, length: .full) }
private func night(_ course: Course) -> Course { Course(stage: course.stage, length: course.length, isNight: true) }

let POINTS = [10, 8, 6, 5, 4, 3, 2, 1]
private let RALLY_PRIZES = [9000.0, 7400, 6200, 5200, 4400, 3700, 3100, 2600]
private let SEASON_PRIZES = [10000.0, 7000, 5000, 2500, 2000, 1600, 1300, 1000]
private let STAGE_WIN = 500.0

extension Season {
  public func prize(position: Int) -> Int { Int(RALLY_PRIZES[position - 1] * wealth) }
  public func bonus(position: Int) -> Int { Int(SEASON_PRIZES[position - 1] * wealth) }
  public var stageWin: Int { Int(STAGE_WIN * wealth) }
}

extension CarId {
  public var price: Int {
    switch self {
    case .golf: 0
    case .volvo: 15000
    case .escort: 17500
    case .delta: 36000
    case .impreza: 42000
    case .yaris: 85000
    }
  }

  /// What parts and repairs cost, in shares of what they cost for the Golf.
  var upkeep: Double {
    switch self {
    case .golf: 1
    case .volvo, .escort: 2
    case .delta, .impreza: 4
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
