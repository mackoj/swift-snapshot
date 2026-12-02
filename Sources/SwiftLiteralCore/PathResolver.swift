import SwiftLiteralReflection
import Foundation

/// Resolves output paths for snapshot files
///
/// `PathResolver` implements the directory and file name resolution logic for snapshot exports.
/// It provides a predictable, deterministic strategy with multiple override layers.
///
/// ## Resolution Priority
///
/// Directory resolution follows this precedence (highest to lowest):
/// 1. `outputBasePath` parameter from ``Literal/export(instance:variableName:file:directory:allowOverwrite:header:context:testName:line:fileID:filePath:)``
/// 2. ``LiteralConfig/setGlobalRoot(_:)``
/// 3. `SWIFT_SNAPSHOT_ROOT` environment variable
/// 4. Default: `__Snapshots__` subdirectory adjacent to calling file
///
/// ## File Naming
///
/// Generated files follow the pattern: `TypeName+variableName.swift`
///
/// Custom names can be specified via the `fileName` parameter.
///
/// ## Example
///
/// ```swift
/// // Default resolution (creates __Snapshots__ next to current file)
/// let url = try Literal.export(
///     instance: user,
///     variableName: "testUser"
/// )
/// // Output: ./MyTests/__Snapshots__/User+testUser.swift
///
/// // With custom directory
/// let url2 = try Literal.export(
///     instance: user,
///     variableName: "adminUser",
///     directory: "/path/to/fixtures"
/// )
/// // Output: /path/to/fixtures/User+adminUser.swift
/// ```
///
/// ## See Also
/// - ``LiteralConfig`` for global directory configuration
/// - ``Literal`` for the main export API
enum PathResolver {
  /// Resolve the output directory for a snapshot
  ///
  /// Determines where snapshot files should be written based on configuration priority.
  ///
  /// ## Resolution Strategy
  ///
  /// 1. **Explicit path**: If `outputBasePath` is provided, use it directly
  /// 2. **Global config**: Check ``LiteralConfig/getGlobalRoot()``
  /// 3. **Environment**: Check `SWIFT_SNAPSHOT_ROOT` environment variable
  /// 4. **Default**: Create `__Snapshots__` adjacent to the calling file
  ///
  /// - Parameters:
  ///   - directory: Optional explicit directory path (highest priority)
  ///   - fileID: Source file identifier (from `#fileID`)
  ///   - filePath: Source file path (from `#filePath`)
  ///   - environment: Where `SWIFT_SNAPSHOT_ROOT` is read. A parameter so tests pass a dictionary instead of
  ///     calling `setenv`, which races with every other thread reading the environment.
  ///
  /// - Returns: URL to the output directory where snapshot files should be written
  static func resolveOutputDirectory(
    directory outputBasePath: String?,
    globalRoot: URL?,
    fileID: StaticString,
    filePath: StaticString,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) -> URL {
    // 1. Explicit outputBasePath
    if let basePath = outputBasePath {
      return URL(fileURLWithPath: basePath)
    }

    // 2. Configuration, handed in by the caller rather than read from a global here.
    if let globalRoot {
      return globalRoot
    }

    // 3. Environment variable
    if let envRoot = environment["SWIFT_SNAPSHOT_ROOT"] {
      return URL(fileURLWithPath: envRoot)
    }

    // 4. Default based on file location
    let filePathStr = "\(filePath)"
    let fileURL = URL(fileURLWithPath: filePathStr)
    let directory = fileURL.deletingLastPathComponent()

    return directory.appendingPathComponent("__Snapshots__")
  }

  /// Resolve the full file path for a snapshot
  ///
  /// Constructs the complete file path including directory and filename.
  ///
  /// ## File Naming Strategy
  ///
  /// - **With custom fileName**: Uses the provided name (appends `.swift` if missing)
  /// - **Default**: Uses pattern `TypeName+variableName.swift`
  ///
  /// ## Example
  ///
  /// ```swift
  /// // Default naming
  /// resolveFilePath(
  ///     typeName: "User",
  ///     variableName: "testUser",
  ///     file: nil,
  ///     outputDirectory: URL(fileURLWithPath: "/fixtures")
  /// )
  /// // Returns: /fixtures/User+testUser.swift
  ///
  /// // Custom naming
  /// resolveFilePath(
  ///     typeName: "User",
  ///     variableName: "testUser",
  ///     file: "UserFixtures",
  ///     outputDirectory: URL(fileURLWithPath: "/fixtures")
  /// )
  /// // Returns: /fixtures/UserFixtures.swift
  /// ```
  ///
  /// - Parameters:
  ///   - typeName: Name of the type being exported
  ///   - variableName: Name of the variable (used in default file naming)
  ///   - file: Optional custom file name (with or without `.swift` extension)
  ///   - outputDirectory: Directory where the file will be created
  ///
  /// - Returns: Complete URL to the snapshot file
  static func resolveFilePath(
    typeName: String,
    variableName: String,
    file fileName: String?,
    outputDirectory: URL
  ) -> URL {
    let finalFileName: String
    if let fileName = fileName {
      finalFileName = fileName.hasSuffix(".swift") ? fileName : "\(fileName).swift"
    } else {
      // Default: TypeName+VariableName.swift
      // Sanitize the type name to ensure it's a valid file name
      let sanitizedTypeName = sanitizeFileName(typeName)
      finalFileName = "\(sanitizedTypeName)+\(variableName).swift"
    }

    return outputDirectory.appendingPathComponent(finalFileName)
  }
  
  /// Sanitize a string to be a valid file name component
  ///
  /// Replaces characters that are invalid in file names with underscores.
  /// This is particularly important for generic types like `User<T>` or `Dictionary<String, Int>`.
  ///
  /// ## Invalid Characters
  ///
  /// The following characters are replaced with underscores:
  /// - Angle brackets: `<` `>`
  /// - Slashes: `/` `\`
  /// - Colons: `:`
  /// - Asterisks: `*`
  /// - Question marks: `?`
  /// - Quotes: `"` `'`
  /// - Pipe: `|`
  /// - Other special characters that might be invalid on some filesystems
  ///
  /// ## Examples
  ///
  /// ```swift
  /// sanitizeFileName("User<Kakou>")
  /// // Returns: "User_Kakou_"
  ///
  /// sanitizeFileName("Dictionary<String, Int>")
  /// // Returns: "Dictionary_String__Int_"
  ///
  /// sanitizeFileName("Array<[String: Int]>")
  /// // Returns: "Array__String__Int__"
  /// ```
  ///
  /// - Parameter name: The string to sanitize for use as a file name
  /// - Returns: A sanitized string safe for use in file names
  private static func sanitizeFileName(_ name: String) -> String {
    // Characters that are typically invalid or problematic in file names across platforms
    let invalidChars: Set<Character> = ["<", ">", ":", "\"", "/", "\\", "|", "?", "*", ",", " "]
    
    let sanitized = name.map { char -> Character in
      if invalidChars.contains(char) {
        return "_"
      } else {
        return char
      }
    }
    
    return String(sanitized)
  }
}
