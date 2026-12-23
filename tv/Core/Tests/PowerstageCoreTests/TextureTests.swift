import XCTest
@testable import PowerstageCore

final class TextureTests: XCTestCase {
  func testPixelsMatchWhatTheBrowserUploads() {
    let canvas = Canvas(width: 2, height: 2)
    canvas.fillStyle = "rgba(255,0,0,1)"
    canvas.fillRect(0, 0, 1, 1)
    canvas.fillStyle = "rgba(0,200,0,0.5)"
    canvas.fillRect(1, 1, 1, 1)
    let (red, clear) = ([255, 0, 0, 255] as [UInt8], [0, 0, 0, 0] as [UInt8])

    let straight = Texture(canvas.image).pixels().rgba
    XCTAssertEqual(Array(straight[0..<4]) + Array(straight[8...]), clear + red + clear)
    XCTAssertEqual(Int(straight[5]), 200, accuracy: 2)
    XCTAssertEqual(Int(straight[7]), 128, accuracy: 1)

    let premultiplied = Texture(canvas.image, TextureOptions(isFlipped: false, isPremultiplied: true)).pixels().rgba
    XCTAssertEqual(Array(premultiplied[0..<12]), red + clear + clear)
    XCTAssertEqual(Int(premultiplied[13]), 100, accuracy: 1)
    XCTAssertEqual(Int(premultiplied[15]), 128, accuracy: 1)
  }
}
