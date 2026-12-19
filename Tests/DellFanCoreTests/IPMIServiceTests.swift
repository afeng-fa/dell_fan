import XCTest
@testable import DellFanCore

final class IPMIServiceTests: XCTestCase {
    private let credentials = IPMICredentials(host: "10.0.0.10", user: "root", password: "calvin")

    private final class RecordingRunner: IPMIRunning {
        private(set) var commands: [IPMICommand] = []
        var handler: (IPMICommand) throws -> IPMIResult

        init(handler: @escaping (IPMICommand) throws -> IPMIResult = { _ in
            IPMIResult(exitCode: 0, stdout: "", stderr: "", duration: 0.01, timedOut: false)
        }) {
            self.handler = handler
        }

        func run(
            _ command: IPMICommand,
            credentials: IPMICredentials,
            timeout: TimeInterval?
        ) async throws -> IPMIResult {
            commands.append(command)
            return try handler(command)
        }
    }

    private func success(stdout: String = "") -> IPMIResult {
        IPMIResult(exitCode: 0, stdout: stdout, stderr: "", duration: 0.01, timedOut: false)
    }

    func testSetAllDisablesAutoThenSetsAllFans() async throws {
        let runner = RecordingRunner()
        let service = IPMIService(runner: runner)

        try await service.setAllFans(percent: 25, credentials: credentials)

        XCTAssertEqual(runner.commands, [.disableAutoMode, .setAllFans(percent: 25)])
    }

    func testSetFanTargetsTheExpectedZone() async throws {
        let runner = RecordingRunner()
        let service = IPMIService(runner: runner)

        try await service.setFan(zone: 5, percent: 40, credentials: credentials)

        XCTAssertEqual(runner.commands, [.disableAutoMode, .setFan(zone: 5, percent: 40)])
    }

    func testPresetDisablesAutoOnceThenSetsSixFans() async throws {
        let runner = RecordingRunner()
        let service = IPMIService(runner: runner)
        let speeds = [15, 23, 20, 20, 23, 15]

        try await service.setPreset(speeds, credentials: credentials)

        XCTAssertEqual(runner.commands.count, 7)
        XCTAssertEqual(runner.commands.first, .disableAutoMode)
        for zone in 0...5 {
            XCTAssertEqual(runner.commands[zone + 1], .setFan(zone: zone, percent: speeds[zone]))
        }
    }

    func testResetSendsAutoModeCommand() async throws {
        let runner = RecordingRunner()
        let service = IPMIService(runner: runner)

        try await service.resetToAuto(credentials: credentials)

        XCTAssertEqual(runner.commands, [.resetToAuto])
    }

    func testFailureStopsSubsequentCommands() async {
        let runner = RecordingRunner { command in
            if command == .disableAutoMode {
                return IPMIResult(
                    exitCode: 1,
                    stdout: "",
                    stderr: "Error: Unable to establish IPMI v2 / RMCP+ session",
                    duration: 0.1,
                    timedOut: false
                )
            }
            return self.success()
        }
        let service = IPMIService(runner: runner)

        do {
            try await service.setAllFans(percent: 25, credentials: credentials)
            XCTFail("Expected an error")
        } catch let error as IPMIError {
            guard case .commandFailed(let exit, let output) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(exit, 1)
            XCTAssertTrue(output.contains("Unable to establish"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertEqual(runner.commands, [.disableAutoMode])
    }

    func testTimeoutIsReportedAsTimeout() async {
        let runner = RecordingRunner { _ in
            IPMIResult(exitCode: 15, stdout: "", stderr: "", duration: 30, timedOut: true)
        }
        let service = IPMIService(runner: runner)

        do {
            try await service.setAllFans(percent: 25, credentials: credentials)
            XCTFail("Expected an error")
        } catch let error as IPMIError {
            guard case .timedOut(let host, _) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(host, "10.0.0.10")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testInvalidSpeedDoesNotRunAnything() async {
        let runner = RecordingRunner()
        let service = IPMIService(runner: runner)

        do {
            try await service.setAllFans(percent: 9, credentials: credentials)
            XCTFail("Expected an error")
        } catch let error as IPMIError {
            XCTAssertEqual(error, .invalidSpeed(9))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertTrue(runner.commands.isEmpty)
    }

    func testPresetWrongCountIsRejected() async {
        let service = IPMIService(runner: RecordingRunner())
        do {
            try await service.setPreset([20, 20], credentials: credentials)
            XCTFail("Expected an error")
        } catch let error as IPMIError {
            XCTAssertEqual(error, .invalidPreset)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testSensorParsingFromStdout() async throws {
        let output = """
        CPU1 Temp        | 45        | degrees C | ok | na | na | na | 85  | 90  | na
        Fan1 RPM         | 4800      | RPM       | ok | na | 600 | 840 | 16800 | 18000 | na
        """
        let runner = RecordingRunner { _ in self.success(stdout: output) }
        let service = IPMIService(runner: runner)

        let rows = try await service.fetchSensors(credentials: credentials)

        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0].name, "CPU1 Temp")
        XCTAssertEqual(rows[1].faultMin, "600")
        XCTAssertEqual(runner.commands, [.readSensors])
    }

    func testSensorsAcceptPartialOutputWithNonZeroExit() async throws {
        let output = "CPU1 Temp | 45 | degrees C | ok | na | na | na | 85 | 90 | na"
        let runner = RecordingRunner { _ in
            IPMIResult(exitCode: 1, stdout: output, stderr: "one dead sensor", duration: 1, timedOut: false)
        }
        let service = IPMIService(runner: runner)

        let rows = try await service.fetchSensors(credentials: credentials)
        XCTAssertEqual(rows.count, 1)
    }

    func testSensorsFailWhenNoRowsAndNonZeroExit() async {
        let runner = RecordingRunner { _ in
            IPMIResult(exitCode: 1, stdout: "", stderr: "boom", duration: 1, timedOut: false)
        }
        let service = IPMIService(runner: runner)

        do {
            _ = try await service.fetchSensors(credentials: credentials)
            XCTFail("Expected an error")
        } catch let error as IPMIError {
            guard case .commandFailed = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
