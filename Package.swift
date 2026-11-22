// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "NotchDock",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "NotchDock",
            path: "Sources/NotchDock",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("CoreWLAN"),
            ]
        )
    ]
)
