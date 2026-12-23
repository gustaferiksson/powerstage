import Foundation

public struct RaceResult {
  public let total: Double
  public let splits: [Double]
  public let trail: [CarPose]
}

// tvOS allows an app 500 kB of defaults, less than six trails can take, so the trails live in a folder.
public final class Results {
  private let defaults: UserDefaults
  private let folder: URL
  private var known: [Course: RaceResult?] = [:]

  public init(defaults: UserDefaults = .standard, folder: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]) {
    (self.defaults, self.folder) = (defaults, folder)
    for stage in StageId.allCases {
      for length in StageLength.allCases {
        let course = Course(stage: stage, length: length)
        defaults.removeObject(forKey: "powerstage.v3.best.\(course.name)")
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("powerstage-ghost-\(course.name).txt"))
      }
    }
  }

  public func best(_ course: Course) -> RaceResult? {
    if let cached = known[course] { return cached }
    let best = read(course)
    known[course] = .some(best)
    return best
  }

  public func save(_ course: Course, _ result: RaceResult) {
    known[course] = result
    defaults.set(([result.total] + result.splits).map { "\($0)" }.joined(separator: ","), forKey: "powerstage.v4.best.\(course.name)")
    do {
      try encodeTrail(result.trail).write(to: trailFile(course), atomically: true, encoding: .utf8)
    } catch {
      NSLog("GAME ghost for %@ was not saved: %@", course.name, String(describing: error))
      try? FileManager.default.removeItem(at: trailFile(course))
    }
  }

  private func trailFile(_ course: Course) -> URL { folder.appendingPathComponent("powerstage-v4-ghost-\(course.name).txt") }

  private func read(_ course: Course) -> RaceResult? {
    let stored = defaults.string(forKey: "powerstage.v4.best.\(course.name)") ?? ""
    let times = stored.split(separator: ",", omittingEmptySubsequences: false).map { Double($0) ?? .nan }
    guard let total = times.first, times.allSatisfy({ $0 > 0 && $0.isFinite }) else { return nil }
    let trail = (try? String(contentsOf: trailFile(course), encoding: .utf8)) ?? ""
    return RaceResult(total: total, splits: Array(times.dropFirst()), trail: decodeTrail(trail, seconds: total))
  }
}
