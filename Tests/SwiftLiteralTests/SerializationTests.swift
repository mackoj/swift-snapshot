#if SWIFT_LITERAL_SERIALIZATION
import Foundation
import Serialization
import SerializationJSON
import SwiftLiteral
import Testing

@CommonDeserializable
private struct SerializedPerson {
  @SerializedName("full_name") let name: String
  let age: Int
  let tags: [String]
  let nickname: String?
}

@JSONDeserializable
private struct JSONPerson {
  let name: String
}

@CommonDeserializable
private struct SerializedMeasurement {
  let reading: Double
}

@Suite struct SerializationTests {
  @Test func commonJSONUsesSwiftFieldsAndTypechecks() throws {
    let json = Array(#"{"full_name":"Alice","age":42,"tags":["one","two"],"nickname":null}"#.utf8)
    let source = try Literal.source(json: json, as: SerializedPerson.self, named: "fixture")
    let value = try JSONDeserializer().deserialize(SerializedPerson.self, from: json.span.bytes)

    #expect(source == (try Literal.source(of: value, named: "fixture")))
    #expect(source.contains("name: \"Alice\""))
    #expect(!source.contains("full_name"))

    let declaration = """
      struct SerializedPerson {
        let name: String
        let age: Int
        let tags: [String]
        let nickname: String?
      }

      """
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("swift-literal-serialization-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("Fixture.swift")
    try (declaration + source).write(to: file, atomically: true, encoding: .utf8)

    let process = Process()
    let xcrun = URL(fileURLWithPath: "/usr/bin/xcrun")
    process.executableURL = FileManager.default.isExecutableFile(atPath: xcrun.path)
      ? xcrun : URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = ["swiftc", "-typecheck", "-swift-version", "6", file.path]
    let output = Pipe()
    process.standardOutput = output
    process.standardError = output
    try process.run()
    let diagnostics = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    #expect(process.terminationStatus == 0, "\(String(decoding: diagnostics, as: UTF8.self))")
  }

  @Test func JSONSpecificConformance() throws {
    let source = try Literal.source(
      json: Array(#"{"name":"Jane"}"#.utf8), as: JSONPerson.self, named: "fixture")
    #expect(source.contains("JSONPerson(name: \"Jane\")"))
  }

  @Test func invalidJSONThrows() {
    #expect(throws: DeserializationError.self) {
      try Literal.source(json: Array(#"{"full_name":1}"#.utf8), as: SerializedPerson.self, named: "fixture")
    }
  }

  @Test func callerCanConfigureDeserializer() throws {
    let json = Array(#"{"reading":"+inf"}"#.utf8)
    let deserializer = JSONDeserializer(
      options: .init(nonConformingFloatDeserializationStrategy: .convertFromString(
        positiveInfinity: "+inf", negativeInfinity: "-inf", nan: "nan")))
    let source = try Literal.source(
      json: json, as: SerializedMeasurement.self, named: "fixture", using: deserializer)
    #expect(source.contains("Double.infinity"))
  }
}
#endif
