// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OpenHolidaysKit",
    platforms: [.macOS(.v13), .iOS(.v16), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    products: [.library(name: "OpenHolidaysKit", targets: ["OpenHolidaysKit"])],
    targets: [
        .target(
            name: "OpenHolidaysKit",
            path: "swift/Sources/OpenHolidaysKit",
            resources: [.copy("Resources/data")]
        ),
        .testTarget(
            name: "OpenHolidaysKitTests",
            dependencies: ["OpenHolidaysKit"],
            path: "swift/Tests/OpenHolidaysKitTests"
        )
    ],
    swiftLanguageModes: [.v6]
)
