import Dependencies
import SwiftLiteralReflection
import Foundation
public import SwiftSyntax
import IssueReporting

/// Source for format configuration.
///
/// Specifies which configuration file to use for code formatting.
/// Choose either `.editorconfig` or `.swift-format`, not both.
///
/// Example:
/// ```swift
/// // Use .editorconfig
/// let configURL = URL(fileURLWithPath: ".editorconfig")
/// LiteralConfig.setFormatConfigSource(.editorconfig(configURL))
///
/// // Or use .swift-format
/// let formatURL = URL(fileURLWithPath: ".swift-format")
/// LiteralConfig.setFormatConfigSource(.swiftFormat(formatURL))
/// ```
public enum FormatConfigSource: Sendable {
  /// Use .editorconfig file for formatting configuration
  case editorconfig(URL)
  /// Use .swift-format JSON file for formatting configuration
  case swiftFormat(URL)
}

/// Global configuration for SwiftLiteral.
///
/// Provides static methods to configure snapshot generation behavior including:
/// - Output directory paths
/// - Global headers for generated files
/// - Code formatting profiles
/// - Format configuration sources (.editorconfig or .swift-format)
/// - Rendering options
///
/// All configuration methods are thread-safe.
///
/// **In a test, a render does not read any of this.** It reads the library defaults, so that
/// tests running at the same time do not change each other. Set what the test needs on
/// ``LiteralConfigurationClient`` with `withDependencies`.
///
/// **Note**: All public configuration methods are only available in DEBUG builds.
/// In release builds, they become no-ops to ensure zero runtime overhead in production.
///
/// Example:
/// ```swift
/// // Configure global settings (DEBUG only)
/// LiteralConfig.setGlobalRoot(URL(fileURLWithPath: "./Fixtures"))
/// LiteralConfig.setGlobalHeader("// Auto-generated fixtures")
///
/// // Configure formatting from .editorconfig
/// let configURL = URL(fileURLWithPath: ".editorconfig")
/// LiteralConfig.setFormatConfigSource(.editorconfig(configURL))
/// ```
public enum LiteralConfig {
  // MARK: - Baseline Library Defaults
  private static let baselineRenderOptions = RenderOptions.default
  private static let baselineFormatProfile = FormatProfile.default
  
  // MARK: - Active Configuration State
  /// Everything an app sets, in one value behind one lock.
  ///
  /// It used to be six `nonisolated(unsafe)` statics guarded by an `NSLock` by convention, which strict
  /// memory safety (SE-0458) rightly flags: nothing stopped a read outside the lock. `LockIsolated` makes
  /// the lock the only way in. Not `Mutex` (SE-0433): it needs macOS 15 and iOS 18.
  private struct State: Sendable {
    var globalRoot: URL?
    var globalHeader: String?
    var formatProfile: FormatProfile = baselineFormatProfile
    var formatConfigSource: FormatConfigSource?
    var renderOptions: RenderOptions = baselineRenderOptions
    var customRenderers = ValueRenderers()
  }
  private static let state = LockIsolated(State())

  /// Set the global root directory for snapshot output
  ///
  /// **Debug Only**: This method only operates in DEBUG builds.
  public static func setGlobalRoot(_ url: URL?) {
    #if DEBUG
    state.withValue { $0.globalRoot = url }
    #else
    reportIssue("LiteralConfig.setGlobalRoot() called in release build. Configuration methods should only be used in DEBUG builds.")
    #endif
  }

  /// Get the global root directory
  ///
  /// **Debug Only**: Returns `nil` in non-DEBUG builds.
  public static func getGlobalRoot() -> URL? {
    #if DEBUG
    return state.value.globalRoot
    #else
    reportIssue("LiteralConfig.getGlobalRoot() called in release build. Configuration methods should only be used in DEBUG builds.")
    return nil
    #endif
  }

  /// Set the global header to be inserted at the top of generated files
  ///
  /// **Debug Only**: This method only operates in DEBUG builds.
  public static func setGlobalHeader(_ header: String?) {
    #if DEBUG
    state.withValue { $0.globalHeader = header }
    #else
    reportIssue("LiteralConfig.setGlobalHeader() called in release build. Configuration methods should only be used in DEBUG builds.")
    #endif
  }

  /// Get the global header
  ///
  /// **Debug Only**: Returns `nil` in non-DEBUG builds.
  public static func getGlobalHeader() -> String? {
    #if DEBUG
    return state.value.globalHeader
    #else
    reportIssue("LiteralConfig.getGlobalHeader() called in release build. Configuration methods should only be used in DEBUG builds.")
    return nil
    #endif
  }

  /// Set the formatting profile
  ///
  /// **Debug Only**: This method only operates in DEBUG builds.
  public static func setFormattingProfile(_ profile: FormatProfile) {
    #if DEBUG
    state.withValue { $0.formatProfile = profile }
    #else
    reportIssue("LiteralConfig.setFormattingProfile() called in release build. Configuration methods should only be used in DEBUG builds.")
    #endif
  }

  /// Get the current formatting profile
  ///
  /// **Debug Only**: Returns default profile in non-DEBUG builds.
  public static func formattingProfile() -> FormatProfile {
    #if DEBUG
    return state.value.formatProfile
    #else
    reportIssue("LiteralConfig.formattingProfile() called in release build. Configuration methods should only be used in DEBUG builds.")
    return baselineFormatProfile
    #endif
  }

  /// Set the render options
  ///
  /// **Debug Only**: This method only operates in DEBUG builds.
  public static func setRenderOptions(_ options: RenderOptions) {
    #if DEBUG
    state.withValue { $0.renderOptions = options }
    #else
    reportIssue("LiteralConfig.setRenderOptions() called in release build. Configuration methods should only be used in DEBUG builds.")
    #endif
  }

  /// Get the current render options
  ///
  /// **Debug Only**: Returns default options in non-DEBUG builds.
  public static func renderOptions() -> RenderOptions {
    #if DEBUG
    return state.value.renderOptions
    #else
    reportIssue("LiteralConfig.renderOptions() called in release build. Configuration methods should only be used in DEBUG builds.")
    return baselineRenderOptions
    #endif
  }

  /// Set the format configuration source (either .editorconfig or .swift-format).
  ///
  /// Use this to specify which configuration file should be used for formatting.
  /// Pass `nil` to use default formatting.
  ///
  /// **Debug Only**: This method only operates in DEBUG builds.
  ///
  /// - Parameter source: The format configuration source, or `nil` for defaults
  ///
  /// Example:
  /// ```swift
  /// let configURL = URL(fileURLWithPath: ".editorconfig")
  /// LiteralConfig.setFormatConfigSource(.editorconfig(configURL))
  /// ```
  public static func setFormatConfigSource(_ source: FormatConfigSource?) {
    #if DEBUG
    state.withValue { $0.formatConfigSource = source }
    #else
    reportIssue("LiteralConfig.setFormatConfigSource() called in release build. Configuration methods should only be used in DEBUG builds.")
    #endif
  }

  /// Get the current format configuration source.
  ///
  /// Returns the currently configured format source, or `nil` if using defaults.
  ///
  /// **Debug Only**: Returns `nil` in non-DEBUG builds.
  ///
  /// - Returns: The format configuration source, or `nil` if none is set
  public static func getFormatConfigSource() -> FormatConfigSource? {
    #if DEBUG
    return state.value.formatConfigSource
    #else
    reportIssue("LiteralConfig.getFormatConfigSource() called in release build. Configuration methods should only be used in DEBUG builds.")
    return nil
    #endif
  }
  
  /// Reset all configuration to library defaults.
  ///
  /// This clears all global settings and restores baseline values for render options
  /// and format profile.
  ///
  /// **Debug Only**: This method only operates in DEBUG builds.
  public static func resetToLibraryDefaults() {
    #if DEBUG
    state.setValue(State())
    #else
    reportIssue("LiteralConfig.resetToLibraryDefaults() called in release build. Configuration methods should only be used in DEBUG builds.")
    #endif
  }
  
  /// Get the library default render options.
  ///
  /// Returns the baseline render options that the library uses when no custom
  /// configuration is set.
  ///
  /// - Returns: The baseline render options
  public static func libraryDefaultRenderOptions() -> RenderOptions {
    return baselineRenderOptions
  }
  
  /// Get the library default format profile.
  ///
  /// Returns the baseline format profile that the library uses when no custom
  /// configuration is set.
  ///
  /// - Returns: The baseline format profile
  public static func libraryDefaultFormatProfile() -> FormatProfile {
    return baselineFormatProfile
  }

  // MARK: - Custom Renderers

  /// Teach the library how to render a type reflection cannot handle.
  ///
  /// ```swift
  /// LiteralConfig.registerRenderer(Phone.self) { phone, _ in
  ///   "Phone(e164: \(literal: phone.e164))"
  /// }
  /// ```
  ///
  /// Lookup is by exact concrete type, and optionals are unwrapped first, so registering
  /// `Phone` covers `Phone?`.
  ///
  /// **Debug Only**: This method only operates in DEBUG builds.
  public static func registerRenderer<Value>(
    _ type: Value.Type,
    render: @escaping @Sendable (Value, RenderContext) throws -> ExprSyntax
  ) {
    #if DEBUG
    state.withValue { $0.customRenderers.register(type, render: render) }
    #else
    reportIssue(
      "LiteralConfig.registerRenderer() called in release build. Custom renderers are a DEBUG-only tool.")
    #endif
  }

  /// Register a `CustomValueRenderer`.
  ///
  /// **Debug Only**: This method only operates in DEBUG builds.
  public static func registerRenderer<R: CustomValueRenderer>(_ rendererType: R.Type) {
    // Bind the function up front rather than capturing `R.Type`. A metatype is not
    // Sendable, and the closure is.
    let render: @Sendable (R.Value, RenderContext) throws -> ExprSyntax = R.render
    registerRenderer(R.Value.self) { value, context in
      try render(value, context)
    }
  }

  /// The renderers a render will consult.
  public static func renderers() -> ValueRenderers {
    #if DEBUG
    return state.value.customRenderers
    #else
    return ValueRenderers()
    #endif
  }

  /// Forget every registered renderer.
  ///
  /// **Debug Only**: This method only operates in DEBUG builds.
  public static func removeAllRenderers() {
    #if DEBUG
    state.withValue { $0.customRenderers = ValueRenderers() }
    #else
    reportIssue(
      "LiteralConfig.removeAllRenderers() called in release build. Custom renderers are a DEBUG-only tool.")
    #endif
  }

}
