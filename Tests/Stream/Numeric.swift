import Testing
import Stream

@Test("Numeric Int")
func int() async throws {
    #expect(try await MemoryStream("42").parse(Int.self) == 42)
}

@Test("Numeric Int negative")
func intNegative() async throws {
    #expect(try await MemoryStream("-42").parse(Int.self) == -42)
}

@Test("Numeric Int empty")
func intEmpty() async throws {
    #expect(try await MemoryStream("").parse(Int.self) == nil)
}

@Test("Numeric Int not a number")
func intNotANumber() async throws {
    #expect(try await MemoryStream("abc").parse(Int.self) == nil)
}

@Test("Numeric Double")
func double() async throws {
    #expect(try await MemoryStream("0.1").parse(Double.self) == 0.1)
    #expect(try await MemoryStream("1.0").parse(Double.self) == 1.0)
    #expect(try await MemoryStream("0.7").parse(Double.self) == 0.7)
    #expect(try await MemoryStream("3.14").parse(Double.self) == 3.14)
    #expect(try await MemoryStream("42").parse(Double.self) == 42)
    #expect(try await MemoryStream("42.").parse(Double.self) == 42)
}

@Test("Numeric Double empty")
func doubleEmpty() async throws {
    #expect(try await MemoryStream("").parse(Double.self) == nil)
}
