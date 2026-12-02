import InlineSnapshotTesting
import Testing

@testable import SwiftLiteralCore

extension LiteralTests {
  @Suite struct PropertyWrapperTests {
    init() {
      LiteralConfig.resetToLibraryDefaults()
    }

    // MARK: - Property Wrapper Tests

    @Test func simplePropertyWrapper() throws {
      @propertyWrapper
      struct Uppercase {
        private var value: String = ""

        var wrappedValue: String {
          get { value }
          set { value = newValue.uppercased() }
        }

        init(wrappedValue: String) {
          self.wrappedValue = wrappedValue
        }
      }

      struct User {
        @Uppercase var name: String
        var age: Int
      }

      let user = User(name: "alice", age: 25)

      let code = try Literal.source(
        of: user,
        named: "testUser"
      )

      assertInlineSnapshot(of: code, as: .description) {
        """
        import Foundation

        extension User { static let testUser: User = User(name: "ALICE", age: 25) }

        """
      }
    }

    @Test func multiplePropertyWrappers() throws {
      @propertyWrapper
      struct Lowercase {
        private var value: String = ""

        var wrappedValue: String {
          get { value }
          set { value = newValue.lowercased() }
        }

        init(wrappedValue: String) {
          self.wrappedValue = wrappedValue
        }
      }

      @propertyWrapper
      struct Clamped {
        private var value: Int

        var wrappedValue: Int {
          get { value }
          set { value = newValue }
        }

        init(wrappedValue: Int) {
          self.value = wrappedValue
        }
      }

      struct GameState {
        @Lowercase var playerName: String
        @Clamped var health: Int
        var score: Int
      }

      let state = GameState(playerName: "WARRIOR", health: 75, score: 1000)

      let code = try Literal.source(
        of: state,
        named: "testState"
      )

      assertInlineSnapshot(of: code, as: .description) {
        """
        import Foundation

        extension GameState {
            static let testState: GameState = GameState(playerName: "warrior", health: 75, score: 1000)
        }

        """
      }
    }

    @Test func propertyWrapperWithComplexType() throws {
      @propertyWrapper
      struct Validated<T> {
        private var value: T

        var wrappedValue: T {
          get { value }
          set { value = newValue }
        }

        init(wrappedValue: T) {
          self.value = wrappedValue
        }
      }

      struct Address {
        let street: String
        let city: String
      }

      struct Person {
        @Validated var name: String
        @Validated var address: Address
        var age: Int
      }

      let person = Person(
        name: "John",
        address: Address(street: "123 Main St", city: "Springfield"),
        age: 30
      )

      let code = try Literal.source(
        of: person,
        named: "testPerson"
      )

      assertInlineSnapshot(of: code, as: .description) {
        """
        import Foundation

        extension Person {
            static let testPerson: Person = Person(
                name: "John",
                address: Address(street: "123 Main St", city: "Springfield"),
                age: 30
            )
        }

        """
      }
    }

    @Test func mixedPropertiesWithAndWithoutWrappers() throws {
      @propertyWrapper
      struct Trimmed {
        private var value: String

        var wrappedValue: String {
          get { value }
          set { value = newValue.trimmingCharacters(in: .whitespaces) }
        }

        init(wrappedValue: String) {
          self.value = wrappedValue.trimmingCharacters(in: .whitespaces)
        }
      }

      struct FormData {
        var id: String
        @Trimmed var username: String
        var isActive: Bool
        @Trimmed var email: String
      }

      let data = FormData(
        id: "123",
        username: "  john_doe  ",
        isActive: true,
        email: "  test@example.com  "
      )

      let code = try Literal.source(
        of: data,
        named: "testFormData"
      )

      assertInlineSnapshot(of: code, as: .description) {
        """
        import Foundation

        extension FormData {
            static let testFormData: FormData = FormData(
                id: "123",
                username: "john_doe",
                isActive: true,
                email: "test@example.com"
            )
        }

        """
      }
    }

    @Test func propertyWrapperWithPointerStorageFails() throws {
      // Combine's @Published keeps its value behind an UnsafeMutablePointer, and Mirror
      // cannot read it. The library used to cast the pointer to a list of likely types
      // and write `nil` when none of them matched. It now says what it cannot do.
      // `@safe` (SE-0458): the pointer is allocated and initialized once and never freed, so every
      // access, from any copy, reads initialized memory. It leaks, which is memory safe.
      @propertyWrapper
      @safe struct MockPublished<Value> {
        var storage: UnsafeMutablePointer<Value>

        var wrappedValue: Value {
          get { unsafe storage.pointee }
          set { unsafe storage.pointee = newValue }
        }

        init(wrappedValue: Value) {
          unsafe storage = UnsafeMutablePointer<Value>.allocate(capacity: 1)
          unsafe storage.initialize(to: wrappedValue)
        }
      }

      struct ViewModel {
        @MockPublished var isLoading: Bool
        var title: String
      }

      let error = #expect(throws: LiteralError.self) {
        try Literal.source(
        of: ViewModel(isLoading: false, title: "Test"),
        named: "testViewModel"
        )
      }

      #expect(error?.description.contains("MockPublished<Bool>") == true)
      #expect(error?.description.contains("isLoading") == true)
    }

    @Test func structWithUnsupportedProperty() throws {
      // Test that when a property can't be rendered, we use nil and continue
      // This simulates having a property that uses an unsupported type
      
      struct SomeUnsupportedType {
        let value: Int
      }
      
      struct ModelWithUnsupported {
        let name: String
        let unsupported: SomeUnsupportedType
        let age: Int
      }
      
      let model = ModelWithUnsupported(
        name: "Alice",
        unsupported: SomeUnsupportedType(value: 42),
        age: 30
      )
      
      // This should not throw - it should generate code with nil for the unsupported property
      let code = try Literal.source(
        of: model,
        named: "testModel"
      )
      
      // The unsupported property should be rendered as nil
      // and other properties should be rendered correctly
      assertInlineSnapshot(of: code, as: .description) {
        """
        import Foundation

        extension ModelWithUnsupported {
            static let testModel: ModelWithUnsupported = ModelWithUnsupported(
                name: "Alice",
                unsupported: SomeUnsupportedType(value: 42),
                age: 30
            )
        }

        """
      }
    }
  }
}
