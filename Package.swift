// swift-tools-version: 5.9
// The Notcholino SDK: what you need to make a plugin or an extension in a project of your own. The app itself is not built from here
// (see project.yml). Start with sdk/README.md.
import PackageDescription

let package = Package(
    name: "Notcholino",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "NotcholinoSDK", targets: ["NotcholinoSDK"]),
        .executable(name: "notcholino", targets: ["notcholino"])
    ],
    targets: [
        .target(name: "NotcholinoSDK", path: "sdk/Sources/NotcholinoSDK"),
        .executableTarget(name: "notcholino", dependencies: ["NotcholinoSDK"], path: "sdk/Sources/notcholino-cli")
    ]
)
