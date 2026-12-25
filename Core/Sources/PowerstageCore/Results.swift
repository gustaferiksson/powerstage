import Foundation

public struct RaceResult {
  public let total: Double
  public let splits: [Double]
  public let trail: [CarPose]
}

private let DAYS_KEPT = 7

// tvOS allows an app 500 kB of defaults, less than six trails can take, so the trails live in a folder.
public final class Results {
  private let defaults: UserDefaults
  private let folder: URL
  private var known: [String: RaceResult?] = [:]

  public init(defaults: UserDefaults = .standard, folder: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0], today: Int = dayNumber()) {
    (self.defaults, self.folder) = (defaults, folder)
    let isOld = { (name: String) -> Bool in
      guard let mark = name.range(of: "-day"), let day = Int(name[mark.upperBound...].prefix { $0.isNumber }) else { return false }
      return day < today - DAYS_KEPT
    }
    for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("powerstage.v5.best.") && isOld(key) { defaults.removeObject(forKey: key) }
    for file in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where file.hasPrefix("powerstage-v5-ghost-") && isOld(file) {
      try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
    }
    for stage in StageId.allCases {
      for length in StageLength.allCases {
        let course = Course(stage: stage, length: length)
        defaults.removeObject(forKey: "powerstage.v3.best.\(course.name)")
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("powerstage-ghost-\(course.name).txt"))
      }
    }
  }

  /// Every car has its own times. Those of the Yaris have the names from before there were other cars.
  public func best(_ course: Course, _ car: CarId = .yaris) -> RaceResult? {
    let name = car == .yaris ? course.name : "\(course.name)-\(car.rawValue)"
    if let cached = known[name] { return cached }
    let best = read(name)
    known[name] = .some(best)
    return best
  }

  public func save(_ course: Course, _ car: CarId = .yaris, _ result: RaceResult) {
    let name = car == .yaris ? course.name : "\(course.name)-\(car.rawValue)"
    known[name] = result
    defaults.set(([result.total] + result.splits).map { "\($0)" }.joined(separator: ","), forKey: "powerstage.v5.best.\(name)")
    do {
      try encodeTrail(result.trail).write(to: trailFile(name), atomically: true, encoding: .utf8)
    } catch {
      NSLog("GAME ghost for %@ was not saved: %@", name, String(describing: error))
      try? FileManager.default.removeItem(at: trailFile(name))
    }
  }

  public func reset() {
    known = [:]
    for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("powerstage.v5.best.") { defaults.removeObject(forKey: key) }
    for file in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where file.hasPrefix("powerstage-v5-ghost-") {
      try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
    }
  }

  private func trailFile(_ name: String) -> URL { folder.appendingPathComponent("powerstage-v5-ghost-\(name).txt") }

  private func read(_ name: String) -> RaceResult? {
    let stored = defaults.string(forKey: "powerstage.v5.best.\(name)") ?? ""
    let times = stored.split(separator: ",", omittingEmptySubsequences: false).map { Double($0) ?? .nan }
    guard let total = times.first, times.allSatisfy({ $0 > 0 && $0.isFinite }) else { return nil }
    let trail = (try? String(contentsOf: trailFile(name), encoding: .utf8)) ?? ""
    return RaceResult(total: total, splits: Array(times.dropFirst()), trail: decodeTrail(trail, seconds: total))
  }
}
