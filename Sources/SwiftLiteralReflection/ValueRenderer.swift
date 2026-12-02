import Foundation
import SwiftParser
import SwiftParserDiagnostics
public import SwiftSyntax

/// Turns a runtime value into the Swift expression that rebuilds it.
///
/// This is the whole engine. Everything else in the package formats what comes out
/// of here or decides where to write it.
///
/// The renderer builds source text, then parses it once at the top. If the text does
/// not parse, rendering fails. A fixture that does not compile is worse than no
/// fixture, so the renderer throws rather than guess.
///
/// Order of attempts, per value:
///
/// 1. Optionals are unwrapped first, so a custom renderer for `T` also covers `T?`.
/// 2. Custom renderers from ``ValueRenderers``.
/// 3. Types the `@SwiftLiteral` macro described, via ``LiteralFields``.
/// 4. Primitives and Foundation types.
/// 5. Arrays, dictionaries, sets, ranges.
/// 6. Reflection over structs, classes, and enums.
public enum ValueRenderer {
  /// Render a value as a Swift expression.
  ///
  /// - Throws: ``LiteralError/unsupportedType(_:path:)`` when nothing can read
  ///   the value, or ``LiteralError/reflection(_:path:)`` when the text it
  ///   produced does not parse.
  public static func render(_ value: Any, context: RenderContext = .init()) throws
    -> ExprSyntax
  {
    let source = try text(value, context: context)
    let parsed = Parser.parse(source: source)
    let diagnostics = ParseDiagnosticsGenerator.diagnostics(for: parsed)
    guard diagnostics.isEmpty,
      let statement = parsed.statements.first,
      let expression = statement.item.as(ExprSyntax.self)
    else {
      throw LiteralError.reflection(
        "Rendered source does not parse as an expression: \(source)",
        path: context.path
      )
    }
    return expression
  }

  // MARK: - Text

  static func text(_ value: Any, context: RenderContext) throws -> String {
    // Optionals first, so a renderer registered for `T` also covers `T?`.
    if let optional = value as? any OptionalProtocol {
      guard let wrapped = optional.snapshotWrappedValue else { return "nil" }
      // A non-nil optional of an optional needs the `.some` back, or `Int??.some(nil)`
      // would render as plain `nil` and come back as a different value.
      let inner = try text(wrapped, context: context)
      return wrapped is any OptionalProtocol ? ".some(\(inner))" : inner
    }

    if !context.renderers.isEmpty, let custom = context.renderers.renderer(for: value) {
      return try custom(value, context).description
    }

    if let exportable = value as? any LiteralFields,
      let rendered = try exportableText(exportable, context: context)
    {
      return rendered
    }

    if let primitive = primitiveText(value) { return primitive }
    if let foundation = try foundationText(value, context: context) { return foundation }

    // One mirror for the rest. Building it is a large part of rendering a struct.
    let mirror = Mirror(reflecting: value)
    if let collection = try collectionText(value, mirror: mirror, context: context) {
      return collection
    }
    return try reflectedText(value, mirror: mirror, context: context)
  }

  // MARK: - Primitives

  /// Integers render as bare digits, and sized integers rely on the literal
  /// converting at the use site. `Int8(3)` and `3` mean the same thing in an
  /// `Int8` position, and the short one reads better in a fixture.
  private static func primitiveText(_ value: Any) -> String? {
    switch value {
    case let v as String: return quoted(v)
    case let v as Bool: return v ? "true" : "false"
    case let v as Character: return "Character(\(quoted(String(v))))"
    case let v as any BinaryInteger: return String(describing: v)
    case let v as Double: return floating(v, type: "Double")
    case let v as Float: return floating(v, type: "Float")
    default: return nil
    }
  }

  /// Swift prints the shortest representation that round-trips, so string
  /// interpolation is exact here. Infinity and NaN have no literal form.
  private static func floating<F: BinaryFloatingPoint & LosslessStringConvertible>(
    _ value: F, type: String
  ) -> String {
    if value.isNaN { return "\(type).nan" }
    if value.isInfinite { return value < 0 ? "-\(type).infinity" : "\(type).infinity" }
    let description = String(value)
    // `String(1)` on a Double gives "1.0", but be sure: an integral-looking literal
    // would type-check as Int in an `Any` position.
    return description.contains(where: { $0 == "." || $0 == "e" }) ? description : description + ".0"
  }

  // MARK: - Foundation

  private static func foundationText(_ value: Any, context: RenderContext) throws -> String?
  {
    switch value {
    case let v as Date:
      return "Date(timeIntervalSince1970: \(floating(v.timeIntervalSince1970, type: "Double")))"
    case let v as UUID:
      return "UUID(uuidString: \(quoted(v.uuidString)))!"
    case let v as URL:
      return "URL(string: \(quoted(v.absoluteString)))!"
    case let v as Decimal:
      return "Decimal(string: \(quoted(v.description)))!"
    case let v as Locale:
      return "Locale(identifier: \(quoted(v.identifier)))"
    case let v as TimeZone:
      return "TimeZone(identifier: \(quoted(v.identifier)))!"
    case let v as Data:
      if v.count <= context.options.dataInlineThreshold {
        // Not `String(format:)`: its C varargs are `@unsafe` under strict memory safety (SE-0458).
        let bytes = v.map(hexByte).joined(separator: ", ")
        return "Data([\(bytes)])"
      }
      return "Data(base64Encoded: \(quoted(v.base64EncodedString())))!"
    default:
      return nil
    }
  }

  // MARK: - Collections

  /// Collections go through `Mirror`, not through `as? [Any]`.
  ///
  /// Casting a `[Int: String]` to `[AnyHashable: Any]` erases the key type, and the
  /// keys then render as strings. `["1": "a"]` is not `[1: "a"]` and does not compile.
  private static func collectionText(
    _ value: Any, mirror: Mirror, context: RenderContext
  ) throws -> String? {
    switch mirror.displayStyle {
    case .collection:
      let elements = try mirror.children.enumerated().map { index, child in
        try text(child.value, context: context.appending(.index(index)))
      }
      return elements.isEmpty ? "[]" : "[\(elements.joined(separator: ", "))]"

    case .set:
      // A set literal is an array literal. `Set([1, 2])` needs the element type to be
      // inferable from the argument; `[1, 2]` reads it off the parameter instead.
      var elements = try mirror.children.map {
        try text($0.value, context: context.appending(path: "[]"))
      }
      if context.options.setDeterminism { elements.sort() }
      return elements.isEmpty ? "[]" : "[\(elements.joined(separator: ", "))]"

    case .dictionary:
      var pairs: [(key: String, value: String)] = []
      for child in mirror.children {
        let entry = Mirror(reflecting: child.value).children.map(\.value)
        guard entry.count == 2 else {
          throw LiteralError.reflection(
            "Dictionary entry is not a key/value pair", path: context.path)
        }
        let key = try text(entry[0], context: context.appending(path: "[key]"))
        let value = try text(entry[1], context: context.appending(.key(key)))
        pairs.append((key, value))
      }
      if context.options.sortDictionaryKeys { pairs.sort { $0.key < $1.key } }
      return pairs.isEmpty
        ? "[:]" : "[\(pairs.map { "\($0.key): \($0.value)" }.joined(separator: ", "))]"

    default:
      if let range = try rangeText(value, mirror: mirror, context: context) { return range }
      return try customCollectionText(value, context: context)
    }
  }

  /// A `Collection` the standard library did not write.
  ///
  /// `IdentifiedArray`, `OrderedSet`, and most collection wrappers take an array in their
  /// initializer, so `TypeName([element, …])` rebuilds them. This is the one place the
  /// renderer guesses at a shape it cannot verify. When the guess is wrong, register a
  /// renderer.
  private static func customCollectionText(_ value: Any, context: RenderContext)
    throws -> String?
  {
    guard let collection = value as? any Collection else { return nil }
    // Opening the existential explicitly. Iterating an `any Collection` directly is what
    // the type checker cannot handle here.
    func erase<C: Collection>(_ collection: C) -> [Any] { collection.map { $0 } }
    var elements: [String] = []
    for (index, element) in _openExistential(collection, do: erase).enumerated() {
      elements.append(try text(element, context: context.appending(.index(index))))
    }
    return "\(String(describing: type(of: value)))([\(elements.joined(separator: ", "))])"
  }

  /// Ranges reflect as plain structs with `lowerBound` and `upperBound`, and there is
  /// no initializer taking those labels. They need their operator form.
  ///
  /// Every struct passes through here, so the labels are checked before the type name,
  /// which costs far more to build.
  private static func rangeText(
    _ value: Any, mirror: Mirror, context: RenderContext
  ) throws -> String? {
    guard mirror.children.count == 2 else { return nil }
    var lower: Any?
    var upper: Any?
    for child in mirror.children {
      if child.label == "lowerBound" { lower = child.value }
      if child.label == "upperBound" { upper = child.value }
    }
    guard let lower, let upper else { return nil }
    let typeName = String(describing: type(of: value))

    let operatorText: String
    if typeName.hasPrefix("ClosedRange<") {
      operatorText = "..."
    } else if typeName.hasPrefix("Range<") {
      operatorText = "..<"
    } else {
      return nil
    }
    let lowerText = try text(lower, context: context.appending(path: "lowerBound"))
    let upperText = try text(upper, context: context.appending(path: "upperBound"))
    return "\(lowerText)\(operatorText)\(upperText)"
  }

  // MARK: - Reflection

  private static func reflectedText(
    _ value: Any, mirror: Mirror, context: RenderContext
  ) throws -> String {
    let typeName = typeName(of: value, context: context)

    switch mirror.displayStyle {
    case .tuple:
      let elements = try mirror.children.enumerated().map { index, child in
        let rendered = try text(child.value, context: context.appending(.element(index)))
        guard let label = child.label, !label.hasPrefix(".") else { return rendered }
        return "\(label): \(rendered)"
      }
      return "(\(elements.joined(separator: ", ")))"

    case .enum:
      return try enumText(value, typeName: typeName, mirror: mirror, context: context)

    case .class:
      // Source is a tree. An object graph is not. Two objects pointing at each other used
      // to recurse until the stack ran out and took the process with it.
      let object = value as AnyObject
      guard !context.hasOpen(object) else {
        throw LiteralError.reflection(
          "'\(typeName)' refers back to itself. A fixture is a tree and cannot express a "
            + "cycle. Break it with @LiteralIgnore, or register a custom renderer",
          path: context.path
        )
      }
      return try structText(
        value, typeName: typeName, mirror: mirror, context: context.opening(object))

    case .struct:
      return try structText(value, typeName: typeName, mirror: mirror, context: context)

    default:
      throw LiteralError.unsupportedType(typeName, path: context.path)
    }
  }

  private static func enumText(
    _ value: Any, typeName: String, mirror: Mirror, context: RenderContext
  ) throws -> String {
    let caseName = enumCaseName(value)
    let prefix = context.options.forceEnumDotSyntax ? "." : "\(typeName)."

    guard let child = mirror.children.first else {
      if let name = caseName { return "\(prefix)\(name)" }
      // No payload and no case name means the enum is imported or otherwise opaque.
      // A raw value still rebuilds it exactly.
      if let raw = (value as? any RawRepresentable)?.rawValue {
        let rawText = try text(raw, context: context.appending(path: "rawValue"))
        return "\(typeName)(rawValue: \(rawText))!"
      }
      throw LiteralError.unsupportedType(typeName, path: context.path)
    }

    // With a payload, the case name is the child's label and the payload is its value.
    let name = child.label ?? caseName
    guard let name else {
      throw LiteralError.unsupportedType(typeName, path: context.path)
    }

    let payload = Mirror(reflecting: child.value)
    let arguments: [String]
    if payload.displayStyle == .tuple {
      // Multiple associated values arrive as one tuple. Its labels are the parameter
      // names, or ".0", ".1" when the case declared them without labels.
      arguments = try payload.children.enumerated().map { index, element in
        let rendered = try text(
          element.value, context: context.appending(.associatedValue(name, index)))
        guard let label = element.label, !label.hasPrefix(".") else { return rendered }
        return "\(label): \(rendered)"
      }
    } else {
      arguments = [try text(child.value, context: context.appending(.associatedValue(name, 0)))]
    }
    return "\(prefix)\(name)(\(arguments.joined(separator: ", ")))"
  }

  private static func structText(
    _ value: Any, typeName: String, mirror: Mirror, context: RenderContext
  ) throws -> String {
    var arguments: [String] = []
    for child in storedProperties(of: mirror) {
      guard let label = child.label else {
        throw LiteralError.reflection(
          "'\(typeName)' has an unlabelled stored property, so no initializer call can be built",
          path: context.path
        )
      }
      let (name, unwrapped) = try propertyWrapperValue(label: label, value: child.value, context: context)
      let rendered = try text(unwrapped, context: context.appending(path: name))
      arguments.append("\(name): \(rendered)")
    }
    if arguments.isEmpty, mirror.displayStyle == .class {
      // A class with no stored properties reflects as empty whether or not it has an
      // initializer worth calling. Say so instead of emitting `Type()` and hoping.
      throw LiteralError.unsupportedType(typeName, path: context.path)
    }
    return "\(typeName)(\(arguments.joined(separator: ", ")))"
  }

  /// Every stored property, including the ones a superclass declared.
  ///
  /// `Mirror.children` stops at the class it was made from. A subclass would render
  /// `Derived(name: "x")` and quietly lose everything `Base` declared, which is both
  /// wrong and unlikely to compile.
  ///
  /// Superclass properties come first, because that is the order a memberwise-style
  /// initializer takes them in.
  private static func storedProperties(of mirror: Mirror) -> [Mirror.Child] {
    guard let superclass = mirror.superclassMirror else { return Array(mirror.children) }
    return storedProperties(of: superclass) + Array(mirror.children)
  }

  /// Fields the `@SwiftLiteral` macro extracted, applied at every depth.
  ///
  /// Depth matters. A redacted property nested three levels down is still a secret.
  private static func exportableText(
    _ exportable: any LiteralFields, context: RenderContext
  ) throws -> String? {
    let fields = exportable.__swiftLiteral_fields()
    guard !fields.isEmpty else { return nil }
    let typeName = typeName(of: exportable, context: context)
    let arguments = try fields.map { field in
      "\(field.label): \(try text(field.value, context: context.appending(path: field.label)))"
    }
    return "\(typeName)(\(arguments.joined(separator: ", ")))"
  }

  /// Unwrap a property wrapper, or say why it cannot be unwrapped.
  ///
  /// A wrapper's backing storage is named `_name`. Two shapes are readable:
  /// a stored `wrappedValue`, or a single stored property that holds the value while
  /// `wrappedValue` is computed on top of it. Both are common.
  ///
  /// Wrappers that keep their value behind a pointer or in framework machinery, such
  /// as `@Published` or SwiftUI's `@State`, are not readable through `Mirror` at all.
  /// The library used to guess at those by casting the pointer to a list of likely
  /// types. It guessed wrong quietly. Now it says so. Mark them `@LiteralIgnore`, or
  /// register a custom renderer.
  private static func propertyWrapperValue(
    label: String, value: Any, context: RenderContext
  ) throws -> (String, Any) {
    guard label.hasPrefix("_") else { return (label, value) }
    let name = String(label.dropFirst())
    let children = Array(Mirror(reflecting: value).children)

    if let wrapped = children.first(where: { $0.label == "wrappedValue" }) {
      return (name, wrapped.value)
    }
    if children.count == 1, let only = children.first, !isPointer(only.value) {
      return (name, only.value)
    }
    throw LiteralError.unsupportedType(
      String(describing: type(of: value)),
      path: context.path + [name]
    )
  }

  private static func isPointer(_ value: Any) -> Bool {
    let name = String(describing: type(of: value))
    return name.hasPrefix("Unsafe") && name.contains("Pointer")
  }

  /// The name to write for a type.
  ///
  /// `String(describing:)` gives the innermost name, so a nested `Order.Line` comes out as
  /// `Line`. That only resolves if the fixture happens to sit somewhere that can see it,
  /// and a fixture is an extension on some other type, so usually it does not.
  ///
  /// `String(reflecting:)` gives the whole path with the module in front. The module comes
  /// off: a fixture in the same module does not need it, and one in another module needs an
  /// import, which `additionalImports` covers.
  ///
  /// Types declared inside a function have no writable name at all — the runtime spells
  /// them `(unknown context at $7f…)` — and generics nest their own qualified names inside
  /// the angle brackets. Both keep the short name, which is what they had before.
  static func typeName(of value: Any, context: RenderContext) -> String {
    context.typeNames.name(of: type(of: value), orMake: typeName(of:))
  }

  static func typeName(of type: Any.Type) -> String {
    let simple = String(describing: type)
    let qualified = String(reflecting: type)

    // A tuple reflects as "(Swift.Int, Swift.String)" and a function as
    // "(Swift.Int) -> Swift.String". Neither is a dotted path, and splitting one produces
    // nonsense like "Int, Swift.String)".
    guard !qualified.contains("(unknown context"),
      !qualified.contains("<"),
      !qualified.hasPrefix("(")
    else {
      return simple
    }

    let components = qualified.split(separator: ".")
    guard components.count > 2 else { return simple }
    return components.dropFirst().joined(separator: ".")
  }

  // MARK: - Strings

  /// Escape only what has to be escaped.
  ///
  /// Accented letters and emoji stay as themselves. Swift source is UTF-8, and a
  /// fixture full of `\u{1F600}` is a fixture nobody reads.
  ///
  /// Works on scalars, not `Character`s: grapheme breaking was the largest cost of rendering
  /// text, and it hid `"\r\n"`, which is one `Character`, from the escapes below.
  static func quoted(_ value: String) -> String {
    var result = "\""
    result.reserveCapacity(value.utf8.count + 2)
    for scalar in value.unicodeScalars {
      switch scalar {
      case "\\": result += "\\\\"
      case "\"": result += "\\\""
      case "\n": result += "\\n"
      case "\r": result += "\\r"
      case "\t": result += "\\t"
      case "\0": result += "\\0"
      // The Unicode general category Control: C0, DEL and C1.
      case "\u{01}"..."\u{1F}", "\u{7F}"..."\u{9F}":
        result += "\\u{\(String(scalar.value, radix: 16, uppercase: true))}"
      default:
        result.unicodeScalars.append(scalar)
      }
    }
    return result + "\""
  }
}

// MARK: - Bytes

/// `0x2A`: two uppercase hex digits, the spelling `Data([…])` literals use.
private func hexByte(_ byte: UInt8) -> String {
  let hex = String(byte, radix: 16, uppercase: true)
  return byte < 0x10 ? "0x0" + hex : "0x" + hex
}

// MARK: - Enum case names

/// The runtime knows the case name even when the type overrides `description`.
///
/// `String(describing:)` is not usable here: a `CustomStringConvertible` enum returns
/// whatever it likes, and that text is not a case name.
@_silgen_name("swift_EnumCaseName")
private func _getEnumCaseName<T>(_ value: T) -> UnsafePointer<CChar>?

private func enumCaseName(_ value: Any) -> String? {
  func name<T>(_ value: T) -> String? {
    // Safety (SE-0458): the runtime returns either null or a NUL-terminated string in the type's
    // reflection metadata, which lives as long as the process. It is copied into a `String` here and
    // the pointer never escapes.
    guard let cString = unsafe _getEnumCaseName(value) else { return nil }
    return unsafe String(cString: cString)
  }
  return _openExistential(value, do: name)
}

// MARK: - Optional erasure

/// `Any` hides whether a value is an optional. This protocol asks it directly.
protocol OptionalProtocol {
  var snapshotWrappedValue: Any? { get }
}

extension Optional: OptionalProtocol {
  var snapshotWrappedValue: Any? {
    switch self {
    case .none: nil
    case .some(let value): value
    }
  }
}
