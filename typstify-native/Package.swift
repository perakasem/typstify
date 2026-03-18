// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "typstify-native",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "typstify-native",
            path: "Sources"
        )
    ]
)
