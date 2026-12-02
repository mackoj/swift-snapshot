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
- **`LiteralConfig` keeps its state in one `LockIsolated` value.** It was six `nonisolated(unsafe)`
  statics guarded by an `NSLock` by convention. The API and its behaviour are unchanged.
