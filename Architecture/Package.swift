// swift-tools-version: 6.2
import PackageDescription

// swift-snapshot's mechanical rules (AGENT.md, CODING_STANDARDS.md) as tests, written with swift-llm-check.
// Test-only and macOS-only, so the library never builds it and its swift-syntax range is unaffected.
// Run from the repository root: `swift test --package-path Architecture`.
let package = Package(
  name: "Architecture",
  platforms: [.macOS(.v14)],
  dependencies: [
    .package(url: "https://github.com/mackoj/swift-llm-check.git", from: "0.5.0"),
    .package(url: "https://github.com/swiftlang/swift-syntax.git", "601.0.0"..<"700.0.0"),
  ],
  targets: [
    .testTarget(
      name: "ArchitectureTests",
      dependencies: [
        .product(name: "LLMCheck", package: "swift-llm-check"),
        .product(name: "SwiftSyntax", package: "swift-syntax"),
      ]
    )
  ],
  swiftLanguageModes: [.v6]
)

// The library's settings (../Package.swift), so this code is held to the same bar.
var strictSettings: [SwiftSetting] {
  [
    .strictMemorySafety(),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .treatAllWarnings(as: .error),
  ]
}

for index in package.targets.indices {
  package.targets[index].swiftSettings = strictSettings
}
