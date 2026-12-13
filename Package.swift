// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nib",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "NibCore"),
        .target(
            name: "NibDevice",
            dependencies: ["NibCore"],
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("IOUSBHost"), .linkedFramework("AppKit")]
        ),
        .executableTarget(name: "nib-driver", dependencies: ["NibCore", "NibDevice"]),
        .executableTarget(
            name: "nib-probe",
            dependencies: ["NibCore"],
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("IOUSBHost")]
        ),
        .testTarget(name: "NibCoreTests", dependencies: ["NibCore"]),
    ]
)
