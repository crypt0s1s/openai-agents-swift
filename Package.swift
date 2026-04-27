// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "openai-agents-swift",
    platforms: [
        .macOS(.v10_15),
        .iOS(.v13),
        .tvOS(.v13),
        .watchOS(.v6),
    ],
    products: [
        .library(
            name: "OpenAIAgentsCore",
            targets: ["OpenAIAgentsCore"]
        ),
        .library(
            name: "OpenAIAgentsOpenAI",
            targets: ["OpenAIAgentsOpenAI"]
        ),
        .library(
            name: "OpenAIAgents",
            targets: ["OpenAIAgents"]
        ),
        .library(
            name: "OpenAIAgentsTesting",
            targets: ["OpenAIAgentsTesting"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/crypt0s1s/openai-swift.git", branch: "main"),
    ],
    targets: [
        .target(
            name: "OpenAIAgentsCore"
        ),
        .target(
            name: "OpenAIAgentsOpenAI",
            dependencies: [
                "OpenAIAgentsCore",
                .product(name: "OpenAI", package: "openai-swift"),
            ]
        ),
        .target(
            name: "OpenAIAgents",
            dependencies: [
                "OpenAIAgentsCore",
                "OpenAIAgentsOpenAI",
            ]
        ),
        .target(
            name: "OpenAIAgentsTesting",
            dependencies: ["OpenAIAgentsCore"]
        ),
        .testTarget(
            name: "OpenAIAgentsCoreTests",
            dependencies: [
                "OpenAIAgentsCore",
                "OpenAIAgentsTesting",
            ]
        ),
        .testTarget(
            name: "OpenAIAgentsOpenAITests",
            dependencies: [
                "OpenAIAgentsOpenAI",
                .product(name: "OpenAI", package: "openai-swift"),
                .product(name: "OpenAITesting", package: "openai-swift"),
            ]
        ),
        .testTarget(
            name: "OpenAIAgentsExamplesTests",
            dependencies: [
                "OpenAIAgents",
                "OpenAIAgentsTesting",
            ]
        ),
    ]
)
