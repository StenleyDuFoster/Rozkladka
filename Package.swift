// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Rozkladka",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "Rozkladka", targets: ["Rozkladka"])],
    targets: [
        .target(name: "LayoutCore"),
        .executableTarget(name: "Rozkladka", dependencies: ["LayoutCore"]),
        .executableTarget(name: "RozkladkaChecks", dependencies: ["LayoutCore"], path: "Tests", exclude: ["UI"]),
        .executableTarget(name: "RozkladkaUISmoke", dependencies: ["LayoutCore"], path: "Tests/UI/Native")
    ]
)
