// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "PowerstageCore",
  platforms: [.iOS(.v17), .tvOS(.v17), .macOS(.v14)],
  products: [.library(name: "PowerstageCore", targets: ["PowerstageCore"])],
  targets: [
    .target(name: "PowerstageCore", resources: [.copy("Assets")]),
    .testTarget(name: "PowerstageCoreTests", dependencies: ["PowerstageCore"], resources: [.copy("Golden")]),
  ],
  swiftLanguageModes: [.v5]
)
