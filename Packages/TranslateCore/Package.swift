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

// GGUF experiment (Cohere 2B on ggml Metal): transcribe.cpp, built locally by Scripts/build_transcribe_cpp.sh.
let transcribeCpp = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("Vendor/TranscribeCpp.xcframework")
let hasTranscribeCpp = FileManager.default.fileExists(atPath: transcribeCpp.path)
// MLX compiles Metal shaders at build time (Xcode's Metal Toolchain component). `touch Vendor/NO_MLX` builds
// without the MLX experiment.
let hasMLX = !FileManager.default.fileExists(atPath: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("Vendor/NO_MLX").path)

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
        ),
        // MLX experiment (Cohere 2B on the GPU).
        .package(url: "https://github.com/ml-explore/mlx-swift", from: "0.30.0"),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "1.1.6"),
    ],
    targets: [
        llamaTarget,
        // Cohere Transcribe 2.0 on MLX, vendored from soniqo/speech-swift (Apache-2.0).
        .target(
            name: "CohereMLX",
            dependencies: [
                .product(name: "MLX", package: "mlx-swift"),
                .product(name: "MLXNN", package: "mlx-swift"),
                .product(name: "MLXFast", package: "mlx-swift"),
                .product(name: "MLXFFT", package: "mlx-swift"),
                .product(name: "Tokenizers", package: "swift-transformers"),
            ],
            path: "Sources/CohereMLX",
            exclude: ["LICENSE-speech-swift.txt"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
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
            ] + (hasTranscribeCpp ? ["CTranscribe"] : []) + (hasMLX ? ["CohereMLX"] : []),
            path: "Sources/TranslateCore",
            resources: [
                .copy("L10n"),
                .copy("Speech/silero-vad-unified-v6.0.0.mlmodelc"),
                .copy("Speech/cohere-transcribe-2.0-nano-coreml.json"),
                .copy("Speech/cohere-transcribe-2.0-coreml.json"),
                .copy("Speech/cohere-transcribe-2.0-mlx-6bit.json"),
                .copy("Speech/cohere-transcribe-2.0-gguf-q6k.json"),
                .copy("Speech/Silero-VAD-LICENSE.txt"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)] + (hasTranscribeCpp ? [.define("GLOSE_TRANSCRIBE_CPP")] : [])
                + (hasMLX ? [.define("GLOSE_MLX")] : [])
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

if hasTranscribeCpp {
    package.targets.append(.binaryTarget(name: "CTranscribe", path: "Vendor/TranscribeCpp.xcframework"))
}
