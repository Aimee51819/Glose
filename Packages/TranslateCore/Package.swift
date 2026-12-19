// swift-tools-version: 6.0
import Foundation
import PackageDescription

// The official llama.cpp release ships iOS-device and macOS slices only. To run in the iOS Simulator,
// build a combined framework with Scripts/build_llama_simulator.sh; it lands in Vendor/ (git-ignored)
// and is picked up here automatically. Release builds use the official, checksummed download.
let localLlama = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("Vendor/llama.xcframework")
let llamaTarget: Target = FileManager.default.fileExists(atPath: localLlama.path)
    ? .binaryTarget(name: "llama", path: "Vendor/llama.xcframework")
    : .binaryTarget(
        name: "llama",
        url: "https://github.com/ggml-org/llama.cpp/releases/download/b13122/llama-b13122-xcframework.zip",
        checksum: "8b2f7a1da0dcdca91f7eb1d77b95d7f63ff66fe811cf33ca6219e59e0e455bfd"
    )

let package = Package(
    name: "TranslateCore",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(
            name: "TranslateCore",
            targets: ["TranslateCore"]
        )
    ],
    dependencies: [
        .package(
            url: "https://github.com/FluidInference/FluidAudio.git",
            revision: "7c22cc6131a618302283e6c13f92e7d66e432ddc"
        )
    ],
    targets: [
        llamaTarget,
        .target(
            name: "LlamaBridge",
            dependencies: ["llama"],
            path: "Sources/LlamaBridge",
            publicHeadersPath: "include",
            cxxSettings: [
                .headerSearchPath("include"),
            ],
            linkerSettings: [
                .linkedFramework("Accelerate"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("Foundation"),
                .linkedLibrary("c++"),
            ]
        ),
        .target(
            name: "TranslateCore",
            dependencies: [
                "LlamaBridge",
                .product(name: "FluidAudio", package: "FluidAudio"),
            ],
            path: "Sources/TranslateCore",
            resources: [
                .copy("L10n"),
                .copy("Speech/silero-vad-unified-v6.0.0.mlmodelc"),
                .copy("Speech/cohere-transcribe-2.0-nano-coreml.json"),
                .copy("Speech/Silero-VAD-LICENSE.txt"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "TranslateCoreTests",
            dependencies: ["TranslateCore"],
            path: "Tests/TranslateCoreTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ],
    cxxLanguageStandard: .cxx17
)
