import Foundation

private let LONGEST = 900.0
private let TELEPORT = 3.0
private let LONG_FLIGHT = 0.45
private let SLOW_MOTION = 0.35

/// A driven stage, frame by frame.
public struct Replay {
  private struct Frame {
    let time: Double
    let state: VehicleState
    let controls: Controls
  }

  private var frames: [Frame] = []
  private var flights: [ClosedRange<Double>] = []
  private var takeOff: Double?

  public init() {}

  public var seconds: Double { frames.last?.time ?? 0 }

  public mutating func record(_ delta: Double, _ state: VehicleState, _ controls: Controls) {
    let time = seconds + delta
    if time > LONGEST { return }
    frames.append(Frame(time: time, state: state, controls: controls))
    if state.isAirborne {
      takeOff = takeOff ?? time
    } else if let start = takeOff {
      if time - start > LONG_FLIGHT { flights.append(start - 0.15...time + 0.2) }
      takeOff = nil
    }
  }

  /// Forgets the last seconds and returns the car as it was before them.
  public mutating func rewind(_ seconds: Double) -> VehicleState? {
    let start = self.seconds - seconds
    frames.removeLast(min(frames.count - 1, frames.reversed().prefix { $0.time > start }.count))
    takeOff = nil
    return frames.last?.state
  }

  /// Long jumps are shown in slow motion.
  public func pace(at time: Double) -> Double { flights.contains { $0.contains(time) } ? SLOW_MOTION : 1 }

  public func moment(at time: Double) -> (state: VehicleState, controls: Controls)? {
    guard let last = frames.last else { return nil }
    if time >= last.time { return (last.state, last.controls) }
    var (low, high) = (0, frames.count - 1)
    while low < high {
      let middle = (low + high) / 2
      if frames[middle].time < time { low = middle + 1 } else { high = middle }
    }
    let (from, to) = (frames[max(0, low - 1)], frames[low])
    if low == 0 || hypot(to.state.x - from.state.x, to.state.z - from.state.z) > TELEPORT { return (to.state, to.controls) }

    let share = (time - from.time) / (to.time - from.time)
    let pose = CarPose(from.state).blended(with: CarPose(to.state), share)
    var state = to.state
    (state.x, state.y, state.z, state.yaw, state.pitch, state.roll, state.steerAngle) = (pose.x, pose.y, pose.z, pose.yaw, pose.pitch, pose.roll, pose.steerAngle)
    for index in state.wheels.indices {
      let before = from.state.wheels[index]
      state.wheels[index].spin = before.spin + (state.wheels[index].spin - before.spin) * share
      state.wheels[index].compression = before.compression + (state.wheels[index].compression - before.compression) * share
    }
    return (state, to.controls)
  }
}
