// swift-tools-version:5.5
// Pacchetto Swift per aprire/modificare il progetto in Xcode (File ▸ Open… ▸ Package.swift).
// L'app installabile "Yaris Fuel.app" si crea con ./build.sh (non serve Xcode, bastano i Command Line Tools).
import PackageDescription

let package = Package(
    name: "YarisFuel",
    platforms: [.macOS(.v12)],
    products: [
        .executable(name: "YarisFuel", targets: ["YarisFuelApp"]),
        .executable(name: "SelfTest", targets: ["SelfTest"]),
    ],
    targets: [
        .target(name: "YarisFuelCore", path: "Sources/YarisFuelCore"),
        .executableTarget(name: "YarisFuelApp", dependencies: ["YarisFuelCore"], path: "Sources/YarisFuelApp"),
        .executableTarget(name: "SelfTest", dependencies: ["YarisFuelCore"], path: "Tests/SelfTest"),
    ]
)
