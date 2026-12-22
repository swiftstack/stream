import Testing
import Stream

@Test("Numeric Int")
func int() async throws {
    var stream = MemoryStream("42")
    #expect(try await stream.parse(Int.self) == 42)
}

@Test("Numeric Int negative")
func intNegative() async throws {
    var stream = MemoryStream("-42")
    #expect(try await stream.parse(Int.self) == -42)
}

@Test("Numeric Int empty")
func intEmpty() async throws {
    var stream = MemoryStream("")
    #expect(try await stream.parse(Int.self) == nil)
}

@Test("Numeric Int not a number")
func intNotANumber() async throws {
    var stream = MemoryStream("abc")
    #expect(try await stream.parse(Int.self) == nil)
}

@Test("Numeric Double")
func double() async throws {
    var zeroOne = MemoryStream("0.1")
    #expect(try await zeroOne.parse(Double.self) == 0.1)
    var one = MemoryStream("1.0")
    #expect(try await one.parse(Double.self) == 1.0)
    var zeroSeven = MemoryStream("0.7")
    #expect(try await zeroSeven.parse(Double.self) == 0.7)
    var pi = MemoryStream("3.14")
    #expect(try await pi.parse(Double.self) == 3.14)
    var integer = MemoryStream("42")
    #expect(try await integer.parse(Double.self) == 42)
    var trailingPeriod = MemoryStream("42.")
    #expect(try await trailingPeriod.parse(Double.self) == 42)
}

@Test("Numeric Double empty")
func doubleEmpty() async throws {
    var stream = MemoryStream("")
    #expect(try await stream.parse(Double.self) == nil)
}
