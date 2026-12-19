import XCTest
@testable import DellFanCore

final class IPMICommandTests: XCTestCase {
    private let credentials = IPMICredentials(
        host: " 192.168.1.50 ",
        user: " root ",
        password: "calvin"
    )

    func testResetCommandMatchesOriginal() throws {
        let args = try IPMICommand.resetToAuto.arguments(credentials: credentials)
        XCTAssertEqual(Array(args.suffix(5)), ["raw", "0x30", "0x30", "0x01", "0x01"])
        XCTAssertEqual(Array(args.prefix(5)), ["-I", "lanplus", "-H", "192.168.1.50", "-U"])
        XCTAssertTrue(args.contains("root"))
        XCTAssertTrue(args.contains("-E"))
        XCTAssertFalse(args.contains("calvin"), "password must not appear in the argument list")
    }

    func testDisableAutoModeMatchesOriginal() {
        XCTAssertEqual(
            IPMICommand.disableAutoMode.rawArguments(),
            ["raw", "0x30", "0x30", "0x01", "0x00"]
        )
    }

    func testSetAllUsesFFAndTwoDigitLowercaseHex() {
        XCTAssertEqual(
            IPMICommand.setAllFans(percent: 25).rawArguments(),
            ["raw", "0x30", "0x30", "0x02", "0xff", "0x19"]
        )
        XCTAssertEqual(
            IPMICommand.setAllFans(percent: 10).rawArguments(),
            ["raw", "0x30", "0x30", "0x02", "0xff", "0x0a"]
        )
        XCTAssertEqual(
            IPMICommand.setAllFans(percent: 100).rawArguments(),
            ["raw", "0x30", "0x30", "0x02", "0xff", "0x64"]
        )
    }

    func testPerFanZonesAreZeroBased() {
        for zone in 0...5 {
            let args = IPMICommand.setFan(zone: zone, percent: 40).rawArguments()
            XCTAssertEqual(args[4], String(format: "0x%02x", zone))
            XCTAssertEqual(args[5], "0x28")
        }
    }

    func testSensorCommandAndTimeout() {
        XCTAssertEqual(IPMICommand.readSensors.rawArguments(), ["sensor"])
        XCTAssertEqual(IPMICommand.readSensors.timeout, 120)
        XCTAssertEqual(IPMICommand.resetToAuto.timeout, 30)
    }

    func testInvalidHostIsRejected() {
        let bad = IPMICredentials(host: "  ", user: "root", password: "x")
        XCTAssertThrowsError(try IPMICommand.resetToAuto.arguments(credentials: bad))

        let spaced = IPMICredentials(host: "192.168.1.2 3", user: "root", password: "x")
        XCTAssertThrowsError(try IPMICommand.resetToAuto.arguments(credentials: spaced))
    }

    func testEmptyUserIsRejected() {
        let bad = IPMICredentials(host: "192.168.1.2", user: "   ", password: "x")
        XCTAssertThrowsError(try IPMICommand.resetToAuto.arguments(credentials: bad))
    }

    func testLabels() {
        XCTAssertEqual(IPMICommand.setFan(zone: 0, percent: 20).label, "风扇 1 设为 20%")
        XCTAssertEqual(IPMICommand.setAllFans(percent: 30).label, "全部风扇设为 30%")
    }
}

final class SpeedStateTests: XCTestCase {
    func testDefaultsMatchOriginal() {
        let state = SpeedState()
        XCTAssertEqual(state.all, 20)
        XCTAssertEqual(state.fans, [20, 20, 20, 20, 20, 20])
    }

    func testAllControlSynchronizesEveryFan() {
        var state = SpeedState()
        state.setFan(2, 35)
        state.setFan(4, 45)
        state.setAll(30)
        XCTAssertEqual(state.all, 30)
        XCTAssertEqual(state.fans, [30, 30, 30, 30, 30, 30])
    }

    func testPerFanChangeDoesNotChangeAllOrOtherFans() {
        var state = SpeedState()
        state.setFan(2, 45)
        XCTAssertEqual(state.all, 20)
        XCTAssertEqual(state.fans, [20, 20, 45, 20, 20, 20])
    }

    func testPresetChangesFansButNotAllControl() {
        var state = SpeedState()
        state.setAll(25)
        state.setPreset([15, 15, 15, 15, 15, 15])
        XCTAssertEqual(state.all, 25)
        XCTAssertEqual(state.fans, [15, 15, 15, 15, 15, 15])
    }

    func testClamping() {
        var state = SpeedState()
        state.setAll(1)
        XCTAssertEqual(state.all, 10)
        state.setFan(0, 200)
        XCTAssertEqual(state.fans[0], 100)
        state.setPreset([0, 50, 100, 101, -3, 42])
        XCTAssertEqual(state.fans, [10, 50, 100, 100, 10, 42])
    }

    func testPresetSpeedsMatchTheWindowsTool() {
        XCTAssertEqual(FanMode.all.map(\.title), [
            "静音模式",
            "单节点模式（左）",
            "单节点模式（右）",
            "双节点模式（节能）",
            "双节点模式（125W）"
        ])
        XCTAssertEqual(FanMode.all[0].speeds, [15, 15, 15, 15, 15, 15])
        XCTAssertEqual(FanMode.all[1].speeds, [25, 40, 30, 25, 20, 20])
        XCTAssertEqual(FanMode.all[2].speeds, [20, 20, 25, 30, 40, 25])
        XCTAssertEqual(FanMode.all[3].speeds, [15, 23, 20, 20, 23, 15])
        XCTAssertEqual(FanMode.all[4].speeds, [25, 40, 30, 30, 40, 25])
    }
}
