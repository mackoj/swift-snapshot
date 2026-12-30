// swift-tools-version: 6.2
import CompilerPluginSupport
import PackageDescription

let serializationEnabled = Context.environment["SWIFT_SERIALIZATION"] == "1"

let package = Package(
  name: "swift-snapshot",
  platforms: serializationEnabled
    ? [.macOS("27"), .iOS("27"), .watchOS("27"), .tvOS("27"), .visionOS("27")]
    : [.macOS(.v13), .iOS(.v16), .watchOS(.v9), .tvOS(.v16)],
  products: [
    .library(
      name: "SwiftLiteral",
      targets: ["SwiftLiteral"]
    ),
    // The rendering engine on its own, for anyone who wants expressions but not files.
    .library(
      name: "SwiftLiteralReflection",
      targets: ["SwiftLiteralReflection"]
    ),
  ],
  dependencies: [
    // 510 is the floor: `MemberMacro`'s `conformingTo:` requirement replaced the 509 one, which is deprecated.
    .package(url: "https://github.com/swiftlang/swift-syntax", "510.0.0"..<"605.0.0"),
    .package(url: "https://github.com/swiftlang/swift-format", "510.0.0"..<"605.0.0"),
    .package(url: "https://github.com/pointfreeco/xctest-dynamic-overlay", from: "1.11.0"),
    .package(url: "https://github.com/pointfreeco/swift-snapshot-testing", "1.18.0"..<"1.20.0"),
    .package(url: "https://github.com/pointfreeco/swift-macro-testing", from: "0.6.0"),
    .package(url: "https://github.com/pointfreeco/swift-dependencies", from: "1.10.0"),
  ],
  targets: [
    // Macro implementation (compiler plugin + public macro definitions)
    .macro(
      name: "SwiftLiteralMacros",
      dependencies: [
        .product(name: "SwiftSyntax", package: "swift-syntax"),
        .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
        .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
        .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
        .product(name: "SwiftDiagnostics", package: "swift-syntax"),
      ],
      path: "Sources/SwiftLiteralMacros"
    ),

    // The rendering engine. Value in, ExprSyntax out. No file I/O, no global config.
    .target(
      name: "SwiftLiteralReflection",
      dependencies: [
        .product(name: "SwiftSyntax", package: "swift-syntax"),
        .product(name: "SwiftParser", package: "swift-syntax"),
        .product(name: "SwiftParserDiagnostics", package: "swift-syntax"),
      ],
      path: "Sources/SwiftLiteralReflection"
    ),

    // Configuration, formatting, path resolution, and writing files.
    .target(
      name: "SwiftLiteralCore",
      dependencies: [
        "SwiftLiteralReflection",
        .product(name: "SwiftSyntax", package: "swift-syntax"),
        .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
        .product(name: "SwiftParser", package: "swift-syntax"),
        .product(name: "SwiftFormat", package: "swift-format"),
        .product(name: "IssueReporting", package: "xctest-dynamic-overlay"),
        .product(name: "Dependencies", package: "swift-dependencies"),
      ],
      path: "Sources/SwiftLiteralCore"
    ),

    // Unified import module (re-exports Core + Macros)
    .target(
      name: "SwiftLiteral",
      dependencies: [
        "SwiftLiteralCore",
        "SwiftLiteralMacros",
      ],
      path: "Sources/SwiftLiteral"
    ),

    // Engine tests. These are the ones that prove the output compiles.
    .testTarget(
      name: "SwiftLiteralReflectionTests",
      dependencies: [
        "SwiftLiteralReflection",
        .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
        .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
      ],
      exclude: ["__Snapshots__"]
    ),

    // Core runtime tests
    .testTarget(
      name: "SwiftLiteralTests",
      dependencies: [
        "SwiftLiteral",
        .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
        .product(name: "InlineSnapshotTesting", package: "swift-snapshot-testing"),
        .product(name: "SwiftParser", package: "swift-syntax"),
        .product(name: "SwiftParserDiagnostics", package: "swift-syntax"),
        // The `.dependency(…)` test trait. Test-only: it links Testing and XCTest.
        .product(name: "DependenciesTestSupport", package: "swift-dependencies"),
      ]
    ),

    // Macro tests
    .testTarget(
      name: "SwiftLiteralMacrosTests",
      dependencies: [
        "SwiftLiteralMacros",
        "SwiftLiteral",
        .product(name: "InlineSnapshotTesting", package: "swift-snapshot-testing"),
        .product(name: "MacroTesting", package: "swift-macro-testing"),
        .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
      ]
    ),
  ],
  swiftLanguageModes: [.v6]
)

// Swift 6.2 is the floor: `.strictMemorySafety()` (SE-0458) and `.treatAllWarnings(as:)` (SE-0480) are 6.2
// manifest APIs. Every first-party target, the macro and the tests included, builds with all of them.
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
  package.traits.insert(.trait(name: "Serialization"))
  package.dependencies.append(
    .package(url: "https://github.com/swiftlang/swift-serialization", .upToNextMinor(from: "0.1.0"))
  )
  for name in ["SwiftLiteralCore", "SwiftLiteralTests"] {
    if let target = package.targets.first(where: { $0.name == name }) {
      target.dependencies.append(
        .product(name: "Serialization", package: "swift-serialization", condition: .when(traits: ["Serialization"]))
      )
      target.dependencies.append(
        .product(name: "SerializationJSON", package: "swift-serialization", condition: .when(traits: ["Serialization"]))
      )
      target.swiftSettings?.append(.define("SWIFT_LITERAL_SERIALIZATION", .when(traits: ["Serialization"])))
    }
  }
}

#if os(macOS)
// Add the documentation compiler plugin if possible
package.dependencies.append(
  .package(url: "https://github.com/apple/swift-docc-plugin", from: "1.4.0")
)
#endif
