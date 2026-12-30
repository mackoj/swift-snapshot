#if SWIFT_LITERAL_SERIALIZATION
public import Serialization
public import SerializationJSON

extension Literal {
  /// Deserialize UTF-8 JSON, then render the resulting value as a Swift fixture.
  ///
  /// Serialization keys and strategies affect decoding only. The generated initializer
  /// uses the value's Swift fields and the usual SwiftLiteral rendering rules.
  @_disfavoredOverload
  public static func source<T: CommonDeserializable>(
    json: [UInt8],
    as type: T.Type,
    named name: String,
    using deserializer: JSONDeserializer = .init(),
    header: String? = nil,
    context: String? = nil,
    additionalImports: [String] = []
  ) throws -> String {
    let value = try deserializer.deserialize(type, from: json.span.bytes)
    return try source(
      of: value, named: name, header: header, context: context, additionalImports: additionalImports)
  }

  /// Deserialize UTF-8 JSON with a JSON-specific conformance, then render the value.
  public static func source<T: JSONDeserializable>(
    json: [UInt8],
    as type: T.Type,
    named name: String,
    using deserializer: JSONDeserializer = .init(),
    header: String? = nil,
    context: String? = nil,
    additionalImports: [String] = []
  ) throws -> String {
    let value = try deserializer.deserialize(type, from: json.span.bytes)
    return try source(
      of: value, named: name, header: header, context: context, additionalImports: additionalImports)
  }
}
#endif
