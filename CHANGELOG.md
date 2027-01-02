# Changelog

## Unreleased

Swift 6.2 is the minimum toolchain. Every target builds with strict memory safety, `ExistentialAny`,
`InternalImportsByDefault`, `MemberImportVisibility` and warnings as errors.

### Changed

- **swift-syntax and swift-format 510 or later.** 509 is dropped: the macro now implements
  `MemberMacro`'s `conformingTo:` requirement, which 509 does not have. Cost: a project pinned to 509
  cannot resolve this version.
- **`@SwiftLiteral` expands `value: self.x as Any`.** An optional property used to make the expansion
  warn "expression implicitly coerced from 'String?' to 'Any'" in your code, an error under
  warnings-as-errors. The rendered fixture is unchanged.
- **An unreadable format config throws `LiteralError.formatting`.** A `.swift-format` or
  `.editorconfig` that exists but does not parse used to escape as Foundation's own error, despite
  `Literal.source` documenting `LiteralError`. A missing file still falls back to the defaults. A
  `catch` that matched the Foundation error must match `LiteralError.formatting` instead.
- **swift-syntax and swift-format 604 are accepted.** The range stopped below 604, so a project that
  needs it could not resolve this package.
- **The package builds on Swift 6.2 again**, the floor it declares. `CustomValueRenderer` now refines
  `SendableMetatype`, so a main-actor-isolated conformance no longer compiles: mark it `nonisolated`.
- **The "cannot render" error says what to do in a test.** It named only
  `LiteralConfig.registerRenderer`, which a test does not read.
- **`LiteralConfig` keeps its state in one `LockIsolated` value.** It was six `nonisolated(unsafe)`
  statics guarded by an `NSLock` by convention. The API and its behaviour are unchanged.
