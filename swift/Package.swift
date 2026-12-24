// swift-tools-version:5.9
import PackageDescription

// Photo Frame for the Mac App Store. AppKit and Core Animation only: no SwiftUI, no async/await.
// Deployment target is macOS 14, the same as the other Mac apps.
let package = Package(
    name: "PhotoFrame",
    platforms: [.macOS(.v14)],
    targets: [
        // Settings, the picker, the folder scan and the date rules: no windows, so it's tested.
        .target(name: "PhotoFrameCore", linkerSettings: [.linkedFramework("ImageIO")]),
        // The full-screen window, Settings, the display hold and the menus.
        .executableTarget(
            name: "PhotoFrame",
            dependencies: ["PhotoFrameCore"],
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("QuartzCore")]
        ),
        .testTarget(name: "PhotoFrameCoreTests", dependencies: ["PhotoFrameCore"]),
    ]
)
