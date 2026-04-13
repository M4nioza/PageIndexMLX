// swift-tools-version: 5.10
import PackageDescription

let mlxDeps: [Target.Dependency] = [
    .product(name: "Transformers", package: "swift-transformers"),
    .product(name: "Tokenizers", package: "swift-transformers"),
    .product(name: "HuggingFace", package: "swift-huggingface"),
    .product(name: "MLXLLM", package: "mlx-swift-lm"),
    .product(name: "MLXVLM", package: "mlx-swift-lm"),
    .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
    .product(name: "MLXHuggingFace", package: "mlx-swift-lm"),
]

let package = Package(
    name: "PageIndexMLX",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/ml-explore/mlx-swift-lm", branch: "main"),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "1.1.0"),
        .package(url: "https://github.com/huggingface/swift-huggingface.git", from: "0.1.3")
    ],
    targets: [
        // Shared engine library (no SwiftUI dependency)
        .target(
            name: "Engine",
            dependencies: mlxDeps,
            path: "Sources/Engine"
        ),
        // macOS GUI app
        .executableTarget(
            name: "PageIndexMLX",
            dependencies: ["Engine"] + mlxDeps,
            path: "Sources/PageIndexMLX"
        ),
        // CLI tool
        .executableTarget(
            name: "PageIndexCLI",
            dependencies: ["Engine"] + mlxDeps,
            path: "Sources/PageIndexCLI"
        ),
    ]
)
