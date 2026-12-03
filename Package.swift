// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "WiFiDoctor",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "WiFiDoctor", targets: ["WiFiDoctor"]),
        .executable(name: "core-checks", targets: ["CoreChecks"]),
    ],
    targets: [
        // Pure rules: no CoreWLAN, no UI, no I/O except the history file.
        .target(name: "WiFiDoctorCore"),
        // The menu bar app: reads Wi-Fi through CoreWLAN and draws the window.
        .executableTarget(name: "WiFiDoctor", dependencies: ["WiFiDoctorCore"]),
        // Offline checks for the core (XCTest/Testing are not available without Xcode).
        .executableTarget(name: "CoreChecks", dependencies: ["WiFiDoctorCore"]),
    ]
)
