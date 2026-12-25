import XCTest
@testable import PowerstageCore

final class LiveryTests: XCTestCase {
  func testEveryCarHasFourLiveriesOfTheSameSize() {
    for id in CarId.allCases {
      XCTAssertEqual(id.liveries.map(\.number), [0, 1, 2, 3])
      XCTAssertEqual(Set(id.liveries.map(\.name)).count, 4)
      let paints = id.liveries.map { paint(CarRig(id, livery: $0.number)) }
      XCTAssertEqual(Set(paints.map(\.size)).count, 1, "\(id)")
      XCTAssertEqual(Set(paints.map(\.pixels)).count, 4, "\(id)")
    }
  }

  func testAnUnknownLiveryGivesTheFirst() {
    XCTAssertEqual(paint(CarRig(.golf, livery: 9)).pixels, paint(CarRig(.golf)).pixels)
  }

  private func paint(_ rig: CarRig) -> (size: [Int], pixels: Data) {
    var image: CGImage?
    rig.root.traverse { node in
      guard let mesh = node as? Mesh, case .paint = mesh.material.variant else { return }
      image = mesh.material.map?.image
    }
    return ([image!.width, image!.height], image!.dataProvider!.data! as Data)
  }
}
