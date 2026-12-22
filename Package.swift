// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SideKick",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "SideKick",
            path: "Sources/SideKick"
        )
    ]
)
