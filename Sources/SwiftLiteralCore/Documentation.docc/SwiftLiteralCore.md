# ``SwiftLiteralCore``

Configuration, formatting, paths, and writing files.

## Overview

The engine lives in `SwiftLiteralReflection` and turns a value into an expression. This
module surrounds it: it decides how the file is formatted, where it goes, and what the
extension around the expression looks like.

### Three steps

1. **Get a value.** Run the app, decode a response, reproduce the bug. Whatever gives you
   the state you care about.

2. **Write it.**

   ```swift
   try Literal.write(order, named: "shippedOrder")
   ```

   `Order+shippedOrder.swift` appears in `__Snapshots__`, next to the file that called it.

3. **Commit it, then use it.**

   ```swift
   #expect(Order.shippedOrder.total == 59.98)
   ```

From then on `Order.shippedOrder` is ordinary Swift. Rename a property and it stops
compiling. <doc:WhatAndWhy> has the argument, and what it costs.

`Literal.write` does nothing in a release build. The call is safe to leave in place.

### JSON via Swift Serialization

```swift
let source = try Literal.source(json: bytes, as: Person.self, named: "alice")
```

Enable the `Serialization` trait and set `SWIFT_SERIALIZATION=1` for package resolution
and builds. This opt-in requires Swift 6.4 and Apple platform version 27. The environment
switch raises the package's platform floors for the entire build.

The value must conform to `CommonDeserializable` or `JSONDeserializable`. Decoding
failures propagate. The decoded value uses the same rendering rules and limits as
`Literal.source(of:)`; compile the fixture before committing it.

### Where to go next

- <doc:Limits>. What reflection cannot do, and what to do instead. Read this one.
- <doc:CustomRenderers>. For the types on that list.
- <doc:Formatting>. Making fixtures look like the rest of your code.

## Topics

### Start here

- <doc:WhatAndWhy>
- <doc:Limits>
- <doc:Architecture>
- <doc:Comparisons>

### Writing values

- ``Literal``

### Configuring

- ``LiteralConfig``
- ``LiteralConfigurationClient``
- ``FormatProfile``
- ``FormatConfigSource``
- <doc:Formatting>

### When reflection is not enough

- <doc:CustomRenderers>
