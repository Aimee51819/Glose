// swift-tools-version: 6.0
import PackageDescription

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
            revision: "503b4bd1bbf7220882de39fe8ae6716aae4132da"
        )
    ],
    targets: [
        .binaryTarget(
            name: "llama",
            url: "https://github.com/ggml-org/llama.cpp/releases/download/b13122/llama-b13122-xcframework.zip",
            checksum: "8b2f7a1da0dcdca91f7eb1d77b95d7f63ff66fe811cf33ca6219e59e0e455bfd"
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
            ],
            path: "Sources/TranslateCore",
            resources: [.copy("L10n")],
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
