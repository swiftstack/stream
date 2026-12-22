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

@Test("Numeric Int bounds and overflow")
func intBounds() async throws {
    var maxStream = MemoryStream("9223372036854775807")
    #expect(try await maxStream.parse(Int.self) == .max)
    var minStream = MemoryStream("-9223372036854775808")
    #expect(try await minStream.parse(Int.self) == .min)
    var overflow = MemoryStream("9223372036854775808")
    #expect(try await overflow.parse(Int.self) == nil)
    var underflow = MemoryStream("-9223372036854775809")
    #expect(try await underflow.parse(Int.self) == nil)
    var leadingZeros = MemoryStream("007")
    #expect(try await leadingZeros.parse(Int.self) == 7)
}

@Test("Numeric Int invalid sign does not consume")
func intInvalidSign() async throws {
    var nonNumber = MemoryStream("-abc")
    #expect(try await nonNumber.parse(Int.self) == nil)
    #expect(try await nonNumber.readUntilEnd().array == Array("-abc".utf8))

    var loneSign = MemoryStream("-")
    #expect(try await loneSign.parse(Int.self) == nil)
    #expect(try await loneSign.readUntilEnd().array == [UInt8]("-".utf8))
}

@Test("Numeric Double signs and exponent")
func doubleSignsAndExponent() async throws {
    var negative = MemoryStream("-3.14")
    #expect(try await negative.parse(Double.self) == -3.14)
    var leadingPeriod = MemoryStream(".5")
    #expect(try await leadingPeriod.parse(Double.self) == 0.5)
    var negativeLeadingPeriod = MemoryStream("-.5")
    #expect(try await negativeLeadingPeriod.parse(Double.self) == -0.5)
    var exponent = MemoryStream("1.5e3")
    #expect(try await exponent.parse(Double.self) == 1500)
    var negativeExponent = MemoryStream("2E-2")
    #expect(try await negativeExponent.parse(Double.self) == 0.02)
}

@Test("Numeric Double invalid input does not consume")
func doubleInvalidInput() async throws {
    var period = MemoryStream(".")
    #expect(try await period.parse(Double.self) == nil)
    #expect(period.position == 0)

    var sign = MemoryStream("-")
    #expect(try await sign.parse(Double.self) == nil)
    #expect(sign.position == 0)

    var invalidExponent = MemoryStream("42e")
    #expect(try await invalidExponent.parse(Double.self) == 42)
    #expect(invalidExponent.position == 2)
    #expect(try await invalidExponent.readUntilEnd().array == [UInt8]("e".utf8))

    var trailingPeriodExponent = MemoryStream("42.e3")
    #expect(try await trailingPeriodExponent.parse(Double.self) == 42)
    #expect(trailingPeriodExponent.position == 3)
    #expect(
        try await trailingPeriodExponent.readUntilEnd().array
        == [UInt8]("e3".utf8))
}

@Test("Numeric parsing through a buffered stream")
func numericBuffered() async throws {
    var minStream = BufferedInputStream(
        baseStream: MemoryStream("-9223372036854775808"),
        capacity: 1)
    #expect(try await minStream.parse(Int.self) == .min)

    var overflow = BufferedInputStream(
        baseStream: MemoryStream("9223372036854775808"),
        capacity: 2)
    #expect(try await overflow.parse(Int.self) == nil)

    var exponential = BufferedInputStream(
        baseStream: MemoryStream("1.5e3"),
        capacity: 1)
    #expect(try await exponential.parse(Double.self) == 1500)

    var invalid = BufferedInputStream(
        baseStream: MemoryStream("-abc"),
        capacity: 1)
    #expect(try await invalid.parse(Int.self) == nil)
    #expect(try await invalid.readUntilEnd().array == Array("-abc".utf8))
}
