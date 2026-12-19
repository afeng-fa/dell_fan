import XCTest
@testable import DellFanCore

final class SensorParserTests: XCTestCase {
    private let fixture = """
    CPU1 Temp        | 45        | degrees C | ok | na | na | na | 85  | 90  | na
    Inlet Temp       | 21        | degrees C | ok | na | na | na | 42  | 47  | na
    Fan1 RPM         | 4800      | RPM       | ok | na | 600 | 840 | 16800 | 18000 | na
    Fan2 RPM         | 4920      | RPM       | ok | na | 600 | 840 | 16800 | 18000 | na
    Voltage 1        | 12.1      | Volts     | ok | na | na | na | 13.2 | 14.0 | na
    Current 1        | 5.2       | Amps      | ok | na | na | na | 20.0 | 22.0 | na
    PSU1 Status      | 0x01      |           | ok | na | na | na | na   | na   | na
    """

    func testParsesFilteredSensorsAndMapsColumns() {
        let rows = SensorParser.parse(fixture)
        XCTAssertEqual(rows.count, 6)
        XCTAssertEqual(rows[0].name, "CPU1 Temp")
        XCTAssertEqual(rows[0].value, "45")
        XCTAssertEqual(rows[0].unit, "degrees C")
        XCTAssertEqual(rows[0].status, "ok")
        XCTAssertEqual(rows[0].faultMin, "na")
        XCTAssertEqual(rows[0].warnMin, "na")
        XCTAssertEqual(rows[0].warnMax, "85")
        XCTAssertEqual(rows[0].faultMax, "90")
        XCTAssertEqual(rows.map(\.name), [
            "CPU1 Temp", "Inlet Temp", "Fan1 RPM", "Fan2 RPM", "Voltage 1", "Current 1"
        ])
    }

    func testLowerThresholdsUseOriginalColumnIndexes() {
        let rows = SensorParser.parse(fixture)
        let fan = rows[2]
        XCTAssertEqual(fan.faultMin, "600")
        XCTAssertEqual(fan.warnMin, "840")
        XCTAssertEqual(fan.warnMax, "16800")
        XCTAssertEqual(fan.faultMax, "18000")
    }

    func testSkipsNonMatchingAndShortLines() {
        let output = """
        PSU1 Status | 0x01 | ok | na | na | na | na | na | na
        CPU1 Temp | broken
        CPU1 Temp | 45 | degrees C | ok | na | na | na | 85 | 90 | na
        """
        let rows = SensorParser.parse(output)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].name, "CPU1 Temp")
        XCTAssertEqual(rows[0].value, "45")
    }

    func testHandlesCarriageReturnsAndEmptyOutput() {
        let output = "Fan1 RPM | 3000 | RPM | ok | na | 100 | 200 | 9000 | 10000 | na\r\n"
        XCTAssertEqual(SensorParser.parse(output).count, 1)
        XCTAssertTrue(SensorParser.parse("").isEmpty)
        XCTAssertTrue(SensorParser.parse("\r\n\r\n").isEmpty)
    }

    func testTrimsWhitespace() {
        let output = "  CPU1 Temp  |  45  |  degrees C  |  ok  |  na  |  na  |  na  |  85  |  90  |  na  \n"
        let row = SensorParser.parse(output)[0]
        XCTAssertEqual(row.name, "CPU1 Temp")
        XCTAssertEqual(row.value, "45")
        XCTAssertEqual(row.unit, "degrees C")
        XCTAssertEqual(row.status, "ok")
        XCTAssertEqual(row.warnMax, "85")
        XCTAssertEqual(row.faultMax, "90")
    }
}
