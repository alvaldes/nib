// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nib",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "NibCore"),
        .executableTarget(
            name: "nib-probe",
            dependencies: ["NibCore"],
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("IOUSBHost")]
        ),
        .testTarget(name: "NibCoreTests", dependencies: ["NibCore"]),
    ]
)
