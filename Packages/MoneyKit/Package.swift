// swift-tools-version: 6.2
import PackageDescription

// Everything of Money iOS that isn't UIKit, WebKit or WidgetKit glue, so `swift test` runs it on macOS.
let package = Package(
    name: "MoneyKit",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [.library(name: "MoneyKit", targets: ["MoneyKit"])],
    targets: [
        .target(name: "MoneyKit"),
        .testTarget(name: "MoneyKitTests", dependencies: ["MoneyKit"]),
    ]
)
