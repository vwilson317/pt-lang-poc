// swift-tools-version:5.9
import PackageDescription

// Platform-independent logic for the Papo iOS app: parsing WhatsApp chats, spotting
// Portuguese in mixed input, lenient answer checking, flashcard scheduling and game
// progress. Foundation only, so `swift test` also runs on Linux/CI.
let package = Package(
    name: "PapoCore",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [
        .library(name: "PapoCore", targets: ["PapoCore"]),
    ],
    targets: [
        .target(
            name: "PapoCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "PapoCoreTests",
            dependencies: ["PapoCore"]
        ),
    ]
)
