// swift-tools-version: 5.9
import PackageDescription

// Runs the app's own calculations twice, asked of the Blood engine and of Swift, and counts every answer that is
// not the same bit for bit. The engine is linked on the command line: see .github/workflows/luma-engine.yml.
let package = Package(
    name: "judge",
    platforms: [.macOS(.v13)],
    dependencies: [.package(path: "../../Packages/LumaCore")],
    targets: [.executableTarget(name: "judge", dependencies: ["LumaCore"])]
)
