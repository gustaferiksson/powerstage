import Foundation
import QuartzCore

/// Collects frame times and logs a summary every `window` frames.
final class FrameStats {
  private let window = 300
  private let lock = NSLock()
  private var intervals: [Double] = []
  private var scripts: [Double] = []
  private var gpus: [Double] = []
  private var lastFrame = 0.0
  private var firstFrame = 0.0
  private var lastScript = 0.0
  private var lastProcessTime = 0.0
  /// Every frame time after the first five seconds.
  private var whole: [Double] = []

  func recordFrame(startedAt start: Double, scriptSeconds: Double) {
    lock.withLock {
      if lastFrame > 0 { intervals.append((start - lastFrame) * 1000) }
      scripts.append(scriptSeconds * 1000)
    }
    if firstFrame == 0 { firstFrame = start }
    let interval = (start - lastFrame) * 1000
    if lastFrame > 0, interval > 30 {
      NSLog("GAME slow frame at %.1f s: %.0f ms, cpu %.1f after %.1f", start - firstFrame, interval, scriptSeconds * 1000, lastScript)
    }
    if start - firstFrame > 5 { whole.append(interval) }
    lastScript = scriptSeconds * 1000
    lastFrame = start
  }

  func recordGpu(seconds: Double) { lock.withLock { gpus.append(seconds * 1000) } }

  /// Nil until a full window has passed.
  func takeSummary() -> String? {
    let taken: ([Double], [Double], [Double])? = lock.withLock {
      guard intervals.count >= window else { return nil }
      defer { (intervals, scripts, gpus) = ([], [], []) }
      return (intervals, scripts, gpus)
    }
    guard let (intervals, scripts, gpus) = taken else { return nil }
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    let processTime = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) * 1000 + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1000
    let perFrame = (processTime - lastProcessTime) / Double(intervals.count)
    lastProcessTime = processTime
    let parts = [("frame", intervals), ("cpu", scripts), ("gpu", gpus), ("since 5 s", whole)].map { name, values in
      let sorted = values.sorted()
      guard let worst = sorted.last else { return "\(name) none" }
      return String(format: "%@ %.1f/%.1f/%.1f", name, sorted[sorted.count / 2], sorted[Int(Double(sorted.count) * 0.95)], worst)
    }
    return parts.joined(separator: "  ") + String(format: " ms (median/p95/worst)  all threads %.1f ms a frame  memory %.0f MB", perFrame, memoryFootprint())
  }
}

func memoryFootprint() -> Double {
  var info = task_vm_info_data_t()
  var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
  let result = withUnsafeMutablePointer(to: &info) { pointer in
    pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
  }
  return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
}
