// swift-tools-version: 5.9
import PackageDescription

// Runs what was written in Blood beside the original, and counts every result that is not the same bit
// for bit. `libluma.a` is built first, into this folder.
let package = Package(
    name: "judge",
    platforms: [.macOS(.v13)],
    dependencies: [.package(path: "../../../Packages/LumaCore")],
    targets: [
        .target(name: "CLuma"),
        .executableTarget(name: "judge", dependencies: ["CLuma", "LumaCore"],
                          linkerSettings: [.unsafeFlags(["-L."]), .linkedLibrary("luma_blood"), .linkedLibrary("m", .when(platforms: [.linux]))]),
    ]
)
