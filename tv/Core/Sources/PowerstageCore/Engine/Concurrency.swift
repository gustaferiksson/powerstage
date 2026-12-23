import Foundation

func concurrentMap<Value>(_ count: Int, _ make: (Int) -> Value) -> [Value] {
  var values = [Value?](repeating: nil, count: count)
  values.withUnsafeMutableBufferPointer { slots in
    let slots = slots
    DispatchQueue.concurrentPerform(iterations: count) { slots[$0] = make($0) }
  }
  return values.map { $0! }
}

final class BackgroundTask<Value> {
  private let group = DispatchGroup()
  private var result: Result<Value, Error>?

  init(_ work: @escaping () throws -> Value) {
    DispatchQueue.global(qos: .userInitiated).async(group: group) { self.result = Result(catching: work) }
  }

  func value() throws -> Value {
    group.wait()
    return try result!.get()
  }
}
