import XCTest
@testable import DellFanCore

final class IPMIToolRunnerTests: XCTestCase {
    private var directory: URL!
    private let credentials = IPMICredentials(host: "10.0.0.10", user: "root", password: "s3cret")

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("dfc-runner-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
        try super.tearDownWithError()
    }

    private func makeScript(_ body: String) throws -> URL {
        let url = directory.appendingPathComponent("fake-ipmitool")
        try ("#!/bin/sh\n" + body + "\n").write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    func testCapturesStdoutStderrExitCodeAndPasswordEnvironment() async throws {
        let script = try makeScript("""
        printf 'pw=%s\\n' "$IPMI_PASSWORD"
        printf 'out-args=%s\\n' "$*"
        printf 'err-line\\n' >&2
        exit 7
        """)

        let runner = IPMIToolRunner(executableURL: script)
        let result = try await runner.run(.resetToAuto, credentials: credentials, timeout: 10)

        XCTAssertEqual(result.exitCode, 7)
        XCTAssertFalse(result.succeeded)
        XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "pw=s3cret\nout-args=-I lanplus -H 10.0.0.10 -U root -E -N 6 -R 1 raw 0x30 0x30 0x01 0x01")
        XCTAssertEqual(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines), "err-line")
        XCTAssertFalse(result.timedOut)
    }

    func testSuccessResult() async throws {
        let script = try makeScript("""
        printf 'done\\n'
        exit 0
        """)
        let runner = IPMIToolRunner(executableURL: script)
        let result = try await runner.run(.readSensors, credentials: credentials, timeout: 10)
        XCTAssertTrue(result.succeeded)
        XCTAssertEqual(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), "done")
    }

    func testTimeoutTerminatesTheProcess() async throws {
        let script = try makeScript("exec sleep 10")
        let runner = IPMIToolRunner(executableURL: script)

        let start = Date()
        let result = try await runner.run(.resetToAuto, credentials: credentials, timeout: 0.4)
        let elapsed = Date().timeIntervalSince(start)

        XCTAssertTrue(result.timedOut)
        XCTAssertFalse(result.succeeded)
        XCTAssertLessThan(elapsed, 5)
    }

    func testLaunchFailureIsReported() async {
        let missing = directory.appendingPathComponent("does-not-exist")
        let runner = IPMIToolRunner(executableURL: missing)

        do {
            _ = try await runner.run(.resetToAuto, credentials: credentials, timeout: 2)
            XCTFail("Expected an error")
        } catch let error as IPMIError {
            guard case .launchFailed = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testInvalidCredentialsFailBeforeLaunching() async throws {
        let script = try makeScript("exit 0")
        let runner = IPMIToolRunner(executableURL: script)

        do {
            _ = try await runner.run(
                .resetToAuto,
                credentials: IPMICredentials(host: " ", user: "root", password: "x"),
                timeout: 2
            )
            XCTFail("Expected an error")
        } catch let error as IPMIError {
            guard case .invalidHost = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}

final class ToolLocatorTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("dfc-tool-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
        try super.tearDownWithError()
    }

    private func makeExecutable(named name: String) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try "#!/bin/sh\nexit 0\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    func testEnvironmentOverrideWins() throws {
        let envTool = try makeExecutable(named: "env-ipmitool")
        let explicitTool = try makeExecutable(named: "explicit-ipmitool")
        let found = ToolLocator.resolve(
            explicit: explicitTool.path,
            bundledResourceURL: nil,
            environment: ["DFC_IPMITOOL": envTool.path, "PATH": "/nonexistent"]
        )
        XCTAssertEqual(found?.path, envTool.path)
    }

    func testExplicitToolIsUsed() throws {
        let explicitTool = try makeExecutable(named: "explicit-ipmitool")
        let found = ToolLocator.resolve(
            explicit: explicitTool.path,
            bundledResourceURL: nil,
            environment: ["PATH": "/nonexistent"]
        )
        XCTAssertEqual(found?.path, explicitTool.path)
    }

    func testBundledToolIsUsed() throws {
        let resources = directory.appendingPathComponent("Contents/Resources", isDirectory: true)
        let bin = resources.appendingPathComponent("bin", isDirectory: true)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let bundled = bin.appendingPathComponent("ipmitool")
        try "#!/bin/sh\nexit 0\n".write(to: bundled, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bundled.path)

        let found = ToolLocator.resolve(
            explicit: nil,
            bundledResourceURL: resources,
            environment: ["PATH": "/nonexistent"]
        )
        XCTAssertEqual(found?.path, bundled.path)
    }

    func testNothingFound() {
        let found = ToolLocator.resolve(
            explicit: nil,
            bundledResourceURL: nil,
            environment: ["PATH": "/nonexistent"]
        )
        XCTAssertNil(found)
    }
}
