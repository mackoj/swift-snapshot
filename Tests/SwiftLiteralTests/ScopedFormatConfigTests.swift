import Dependencies
import Foundation
import Testing

@testable import SwiftLiteralCore

extension LiteralTests {
  /// A format config scoped with `withDependencies` applies whole, without touching `LiteralConfig`.
  @Suite struct ScopedFormatConfigTests {
    struct Point { let x: Int; let y: Int }

    /// `{"tabs": 1}` is a setting `FormatProfile` does not carry, so only the full
    /// `.swift-format` configuration can produce a tab.
    @Test func scopedSwiftFormatFileAppliesWhole() throws {
      let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ScopedFormatConfigTests-\(UUID().uuidString)")
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: directory) }
      let url = directory.appendingPathComponent(".swift-format")
      try #"{"version": 1, "indentation": {"tabs": 1}}"#.write(to: url, atomically: true, encoding: .utf8)

      let code = try withDependencies {
        $0.literalConfiguration.formatConfigSource = { .swiftFormat(url) }
      } operation: {
        try Literal.source(of: Point(x: 1, y: 2), named: "origin")
      }

      #expect(code.contains("\n\tstatic let origin"))
    }

    /// A config file that exists but does not parse used to escape as Foundation's own error, despite
    /// `Literal.source` documenting `LiteralError`. It now arrives as `LiteralError.formatting`.
    @Test func unreadableSwiftFormatFileThrowsLiteralError() throws {
      let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ScopedFormatConfigTests-\(UUID().uuidString)")
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: directory) }
      let url = directory.appendingPathComponent(".swift-format")
      try #"{"version": 1, "indentation": "#.write(to: url, atomically: true, encoding: .utf8)

      let error = #expect(throws: LiteralError.self) {
        try withDependencies {
          $0.literalConfiguration.formatConfigSource = { .swiftFormat(url) }
        } operation: {
          try Literal.source(of: Point(x: 1, y: 2), named: "origin")
        }
      }
      guard case .formatting(let message) = error else {
        Issue.record("Expected .formatting, got \(String(describing: error))")
        return
      }
      #expect(message.contains(".swift-format"))
    }
  }
}
