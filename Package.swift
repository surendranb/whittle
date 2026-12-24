// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Whittle",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "WhittleCore"),
        .executableTarget(
            name: "Whittle",
            dependencies: ["WhittleCore"],
            path: "Sources/Whittle"
        ),
    ]
)

