// swift-tools-version: 6.0
import PackageDescription

// Synthetic guitar TAB training/test data generator for macOS.
let package = Package(
    name: "TabOMRDataGen",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "tab-datagen", path: "Sources/tab-datagen"),
    ],
    swiftLanguageModes: [.v5]
)
