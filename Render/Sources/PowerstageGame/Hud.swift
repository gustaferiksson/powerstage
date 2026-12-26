import Foundation
import Observation
import PowerstageCore

public enum MenuItem: Hashable {
  case stage(StageId), start, length, night, freeCar, ghost, sound, resume, restart, leave, replay
  case career, rally, garage, retire, seasons, season(Int), again(rally: Int, season: Int), car(CarId), component(Component), level(Component, Int), repair(DamagePart), carryOn
  case trial, daily, driveDaily, driver, deal(Int), livery(Int), title, reset, resetAll
}

enum MenuScreen { case title, career, garage, report, deals, daily, driver, seasons, reset }

struct StageCard: Equatable {
  let id: StageId
  let name: String
  let place: String
  let kilometres: Double
  let best: Double?
  let medal: Medal?
}

struct ShownNote {
  let note: PaceNote
  let metres: Double
}

struct Split: Equatable {
  let name: String
  let time: String
  let delta: Delta
}

struct Finish {
  let name: String
  let seconds: Double
  let best: Double?
  let medal: Medal?
  var daily: DailyReport?
  var news: [News] = []
}

/// The stage of the day. The times come when the road is measured.
struct DailyCard {
  let day: Int
  let course: Course
  let car: CarId
  var kilometres: Double?
  var times: [Medal: Double] = [:]
}

/// A drive to compare handlings, where everything changes without a menu.
struct Trial {
  var car = CarId.yaris
  var handling = 0
}

struct Delta: Equatable {
  let text: String
  /// Negative is faster. Nil without a time to compare with.
  let sign: Int?

  init(_ seconds: Double, best: Double?) {
    guard let best else {
      (text, sign) = ("First run", nil)
      return
    }
    let delta = seconds - best
    text = (delta > 0 ? "+" : "−") + String(format: "%.2f", abs(delta))
    sign = delta > 0 ? 1 : -1
  }
}

/// The columns of parts in the garage, the longest first so that every row starts at the left.
let partColumns = [ComponentGroup.engine, .chassis, .drivetrain].map { group in (group, Component.allCases.filter { $0.group == group }) }
private let partRows = partColumns[0].1.indices.map { row in partColumns.compactMap { $0.1.indices.contains(row) ? $0.1[row] : nil } }

func formatTime(_ seconds: Double) -> String {
  let tenths = Int(seconds * 10)
  return String(format: "%d:%04.1f", tenths / 600, Double(tenths % 600) / 10)
}

private let finishGuard = 0.8

/// Everything the HUD shows. Each value is written only when it changes, so that a frame redraws only what moved.
@Observable
public final class Hud {
  public private(set) var mode = GameMode.loading
  public var failure: String?
  public var hasPad = false
  /// Which menu is open while the mode is title.
  private(set) var screen = MenuScreen.title
  var career: Career?
  var report: StageReport?
  var retired: RallyReport?
  /// Something costly that waits for a second press.
  private(set) var armed: MenuItem?
  /// The part whose levels are open for choice in the garage.
  private(set) var openPart: Component?
  /// True while the liveries of the selected car are open for choice in the garage.
  private(set) var isPainting = false
  /// What the cars in the garage can do, as far as it is measured.
  var figures: [Build: CarFigures] = [:]
  var daily: DailyCard?
  var isCareerStage = false
  var isDailyStage = false
  var isTrial = false
  var trial = Trial()
  /// Whose ghost it is.
  var gapName = "Ghost"
  var freeCar = CarId.yaris
  var rpmLimit = 8400.0
  var progress = 0.0

  var cards: [StageCard] = []
  var stage = StageId.snow
  var length = StageLength.full
  var isNight = false
  var hasGhost = true
  var hasSound = true
  var finish = Finish(name: "", seconds: 0, best: nil, medal: nil)
  private(set) var selection: MenuItem?

  private(set) var distance = "0.00"
  private(set) var time = "0:00.0"
  private(set) var gapTenths: Int?
  private(set) var place: Int?
  private(set) var isOffRoad = false
  private(set) var notes: [PaceNote] = []
  private(set) var metres: [Int] = []
  private(set) var speed = 0
  private(set) var gear = 1
  private(set) var lit = 0
  private(set) var throttle = 0.0
  private(set) var brake = 0.0

  private(set) var count: String?
  var isWaiting: Bool { count != nil && count != "Go" }
  private(set) var split: Split?
  private(set) var message: String?
  private(set) var cut = 0.0
  @ObservationIgnored private var secondsLeft: [PartialKeyPath<Hud>: Double] = [:]
  @ObservationIgnored private var secondsInMode = 0.0

  static let segments = 30

  public init() {}

  var isTooSoonToConfirm: Bool { (mode == .finished || screen == .report) && secondsInMode < finishGuard }

  /// Where back leads out of the app.
  public var isAtTop: Bool { mode == .title && screen == .title }

  func showReport(_ report: StageReport) {
    (self.report, retired, screen) = (report, nil, .report)
    setMode(.finished)
  }

  func showRetirement(_ report: RallyReport?) {
    (self.report, retired) = (nil, report)
    open(.report)
  }

  /// The buttons of the open screen, row by row.
  private var menu: [[MenuItem]] {
    switch mode {
    case .title:
      switch screen {
      case .title: [[.career, .daily, .driver, .trial]] + stageRows + [[.start], [.freeCar, .length, .night, .ghost, .sound], [.reset]]
      case .career: careerMenu
      case .deals: career?.offers.indices.map { [.deal($0)] } ?? []
      case .daily: [[.driveDaily]]
      case .driver: [[.title]]
      case .reset: [[.title, .resetAll]]
      case .garage where isPainting: [(0..<LIVERIES).map(MenuItem.livery)]
      case .garage where openPart != nil: [(0...Component.maxLevel).map { .level(openPart!, $0) }]
      case .garage: [CarId.allCases.map(MenuItem.car)] + partRows.map { $0.map(MenuItem.component) } + [DamagePart.allCases.map(MenuItem.repair)]
      case .report: [[.carryOn]]
      case .seasons: seasonsMenu
      }
    case .paused: [[.resume], [.restart], [.leave], [.ghost, .sound]]
    case .finished: screen == .report ? [[.carryOn, .replay]] : [[.restart, .replay, .leave]]
    case .loading, .driving, .replay: []
    }
  }

  static let stagesInRow = 4

  private var stageRows: [[MenuItem]] {
    let stages = StageId.allCases.map(MenuItem.stage)
    return stride(from: 0, to: stages.count, by: Hud.stagesInRow).map { Array(stages[$0..<min($0 + Hud.stagesInRow, stages.count)]) }
  }

  private var careerMenu: [[MenuItem]] {
    guard let career else { return [] }
    if let season = career.startableSeasons.last { return [[.season(season.number)], [.garage, .seasons]] }
    return [[.rally], career.progress == nil ? [.garage, .seasons] : [.garage, .retire]]
  }

  private var seasonsMenu: [[MenuItem]] {
    let seasons = career?.unlockedSeasons ?? []
    let rows = (0..<(seasons.map(\.rallies.count).max() ?? 0)).map { rally in
      seasons.filter { $0.rallies.indices.contains(rally) }.map { MenuItem.again(rally: rally, season: $0.number) }
    }
    return [seasons.map { .season($0.number) }] + rows
  }

  /// False when there is no button that way.
  func move(_ direction: Action) -> Bool {
    let menu = menu
    guard let selection, let row = menu.firstIndex(where: { $0.contains(selection) }), let column = menu[row].firstIndex(of: selection) else { return false }
    let nextRow = row + (direction == .up ? -1 : direction == .down ? 1 : 0)
    let nextColumn = column + (direction == .left ? -1 : direction == .right ? 1 : 0)
    guard menu.indices.contains(nextRow) else { return false }
    if nextRow == row && !menu[row].indices.contains(nextColumn) { return false }
    self.selection = menu[nextRow][min(nextColumn, menu[nextRow].count - 1)]
    armed = nil
    return true
  }

  func open(_ next: MenuScreen) {
    screen = next
    (armed, openPart, isPainting) = (nil, nil, false)
    setMode(.title)
  }

  func open(_ part: Component, at level: Int) { (openPart, selection) = (part, .level(part, level)) }

  /// The car in use, and what the selected button would make of it.
  var builds: (now: Build, next: Build)? {
    guard screen == .garage, let career else { return nil }
    let now = Build(career.selected)
    var next = now
    switch selection {
    case .car(let car): next = career.cars.first { $0.setup.car == car }.map(Build.init) ?? Build(car)
    case .component(let part): next.setup[part] += 1
    case .level(let part, let level): next.setup[part] = level
    case .repair(let part): next.repair(part)
    default: break
    }
    return (now, next)
  }

  func openLiveries() {
    guard let car = career?.selected else { return }
    (isPainting, selection) = (true, .livery(car.livery))
  }

  /// False when neither a part nor the liveries are open.
  func closePart() -> Bool {
    if isPainting, let car = career?.selected.setup.car {
      (isPainting, selection) = (false, .car(car))
      return true
    }
    guard let part = openPart else { return false }
    (openPart, selection) = (nil, .component(part))
    return true
  }

  /// True on the second press.
  func confirmsTwice(_ item: MenuItem) -> Bool {
    if armed == item { armed = nil } else { armed = item; return false }
    return true
  }

  func setMode(_ next: GameMode) {
    mode = next
    secondsInMode = 0
    selection = switch next {
    case .title: screen == .title ? .career : screen == .garage ? career.map { .car($0.selected.setup.car) } : screen == .seasons ? career.map { .season($0.season.number) } : menu.first?.first
    case .paused: .resume
    case .finished: screen == .report ? .carryOn : .restart
    case .loading, .driving, .replay: nil
    }
  }

  /// After loading, the button that asked for it stays selected.
  func reopenTitle(at item: MenuItem?) {
    setMode(.title)
    if let item, menu.contains(where: { $0.contains(item) }) { selection = item }
  }

  /// Back from a replay, to the button that started it.
  func endReplay() {
    setMode(.finished)
    selection = .replay
  }

  func showReplay(seconds: Double) { write(\.time, formatTime(seconds)) }

  func beginRun() {
    (count, split, message, cut) = (nil, nil, nil, 1)
    secondsLeft.removeAll()
  }

  func showCount(_ left: Int) {
    count = left == 0 ? "Go" : String(left)
    secondsLeft[\Hud.count] = left == 0 ? 1 : nil
  }

  func showSplit(kilometre: Int, seconds: Double, best: Double?) {
    split = Split(name: "Kilometre \(kilometre)", time: formatTime(seconds), delta: Delta(seconds, best: best))
    secondsLeft[\Hud.split] = 4
  }

  func showMessage(_ text: String) {
    message = text
    secondsLeft[\Hud.message] = 1.8
  }

  /// Lets shown things run out.
  func pass(_ delta: Double) {
    secondsInMode += delta
    if cut > 0 { cut = max(0, cut - delta / 0.45) }
    for (key, seconds) in secondsLeft {
      secondsLeft[key] = seconds > delta ? seconds - delta : nil
      if seconds > delta { continue }
      if key == \Hud.count { count = nil }
      if key == \Hud.split { split = nil }
      if key == \Hud.message { message = nil }
    }
  }

  func show(state: VehicleState, controls: Controls, distance: Double, time: Double, gap: Double?, place: Int?, notes: [ShownNote], halfWidth: Double) {
    write(\.distance, String(format: "%.2f", distance / 1000))
    write(\.time, formatTime(time))
    write(\.gapTenths, gap.map { Int(($0 * 10).rounded()) })
    write(\.place, place)
    write(\.isOffRoad, abs(state.offset) > halfWidth)
    if self.notes.map(\.id) != notes.map(\.note.id) { self.notes = notes.map(\.note) }
    write(\.metres, notes.map { max(0, Int(($0.metres / 10).rounded()) * 10) })
    write(\.speed, Int((abs(state.forwardSpeed) * 3.6).rounded()))
    write(\.gear, state.gear)
    write(\.lit, Int((min(max(state.rpm / rpmLimit, 0), 1) * Double(Self.segments)).rounded()))
    write(\.throttle, (min(max(controls.throttle, 0), 1) * 50).rounded() / 50)
    write(\.brake, (min(max(controls.brake, 0), 1) * 50).rounded() / 50)
  }

  private func write<Value: Equatable>(_ key: ReferenceWritableKeyPath<Hud, Value>, _ value: Value) {
    if self[keyPath: key] != value { self[keyPath: key] = value }
  }
}
