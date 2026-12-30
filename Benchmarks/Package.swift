// swift-tools-version: 6.2
import PackageDescription

let serializationEnabled = Context.environment["SWIFT_SERIALIZATION"] == "1"

// swift-snapshot's benchmarks, on ordo-one/benchmark (https://www.swift.org/blog/benchmarks/). A separate
// package so the library's users never build the benchmark dependency. Run from the repository root:
// `swift package --package-path Benchmarks benchmark`. Needs jemalloc (`brew install jemalloc`) for malloc counts.
let package = Package(
  name: "Benchmarks",
  platforms: serializationEnabled ? [.macOS("27")] : [.macOS(.v14)],
  dependencies: [
    .package(
      name: "swift-snapshot", path: "..",
      traits: serializationEnabled ? [.defaults, "Serialization"] : [.defaults]
    ),
    // Benchmark 1.42 raised its macOS floor to 15. The default harness still supports 14.
    serializationEnabled
      ? .package(url: "https://github.com/ordo-one/benchmark.git", from: "1.38.0")
      : .package(url: "https://github.com/ordo-one/benchmark.git", "1.38.0"..<"1.42.0"),
  ],
  targets: [
    .executableTarget(
      name: "SwiftLiteralBenchmarks",
      dependencies: [
        .product(name: "Benchmark", package: "benchmark"),
        .product(name: "SwiftLiteral", package: "swift-snapshot"),
        .product(name: "SwiftLiteralReflection", package: "swift-snapshot"),
      ],
      path: "Benchmarks/SwiftLiteralBenchmarks",
      plugins: [
        .plugin(name: "BenchmarkPlugin", package: "benchmark")
      ]
    ),
    // Reads two `benchmark --format markdown` outputs and prints each benchmark's p50 before and after.
    .executableTarget(name: "p50", path: "Tools/P50"),
    // Reads an exported Time Profiler table and prints the hottest functions (scripts/profile.sh).
    .executableTarget(name: "hotspots", path: "Tools/Hotspots"),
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

if serializationEnabled {
  package.dependencies.append(
    .package(url: "https://github.com/swiftlang/swift-serialization", .upToNextMinor(from: "0.1.0"))
  )
  if let target = package.targets.first(where: { $0.name == "SwiftLiteralBenchmarks" }) {
    target.dependencies.append(.product(name: "Serialization", package: "swift-serialization"))
    target.dependencies.append(.product(name: "SerializationJSON", package: "swift-serialization"))
    target.swiftSettings?.append(.define("SWIFT_LITERAL_SERIALIZATION"))
  }
}
