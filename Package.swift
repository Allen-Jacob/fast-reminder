// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RemindMeFaster",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "RemindMeFaster", targets: ["RemindMeFaster"])],
    targets: [
        .target(name: "DateParsing"),
        .target(name: "CaptureSupport"),
        .executableTarget(name: "RemindMeFaster", dependencies: ["DateParsing", "CaptureSupport"],
                          swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "DateParsingTests", dependencies: ["DateParsing"]),
        .testTarget(name: "CaptureSupportTests", dependencies: ["CaptureSupport"])
    ]
)
