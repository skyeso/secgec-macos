// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Secgec",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "SecgecCore", targets: ["SecgecCore"]),
        .executable(name: "Secgec", targets: ["Secgec"])
    ],
    targets: [
        .target(
            name: "SecgecCore",
            path: "Sources/SecgecCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .executableTarget(
            name: "Secgec",
            dependencies: ["SecgecCore"],
            path: "Sources/SecgecApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
