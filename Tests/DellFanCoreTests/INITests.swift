import XCTest
@testable import DellFanCore

final class INITests: XCTestCase {
    func testParsesSectionsCaseInsensitively() {
        let text = """
        ; a comment
        [IPMI]
        IP=192.168.1.100
        User = root
        password=calvin
        # another comment

        [other]
        key=value
        """
        let values = INI.parse(text)
        XCTAssertEqual(INI.value(in: values, section: "ipmi", key: "ip"), "192.168.1.100")
        XCTAssertEqual(INI.value(in: values, section: "IPMI", key: "USER"), "root")
        XCTAssertEqual(INI.value(in: values, section: "ipmi", key: "password"), "calvin")
        XCTAssertEqual(INI.value(in: values, section: "other", key: "key"), "value")
    }

    func testUpdatePreservesCommentsAndOtherSections() {
        let original = """
        ; keep me
        [ipmi]
        ip=1.2.3.4
        user=admin

        [unrelated]
        alpha=beta
        """
        let updated = INI.updating(
            original,
            section: "ipmi",
            values: [("ip", "10.0.0.5"), ("password", "secret")]
        )
        let values = INI.parse(updated)
        XCTAssertEqual(INI.value(in: values, section: "ipmi", key: "ip"), "10.0.0.5")
        XCTAssertEqual(INI.value(in: values, section: "ipmi", key: "user"), "admin")
        XCTAssertEqual(INI.value(in: values, section: "ipmi", key: "password"), "secret")
        XCTAssertEqual(INI.value(in: values, section: "unrelated", key: "alpha"), "beta")
        XCTAssertTrue(updated.contains("; keep me"))
    }

    func testCreatesMissingSection() {
        let updated = INI.updating("", section: "ipmi", values: [("ip", "1.1.1.1")])
        XCTAssertEqual(updated, "[ipmi]\nip=1.1.1.1\n")
        let values = INI.parse(updated)
        XCTAssertEqual(INI.value(in: values, section: "ipmi", key: "ip"), "1.1.1.1")
    }

    func testSanitizesNewlines() {
        let updated = INI.updating(
            "[ipmi]\n",
            section: "ipmi",
            values: [("password", "first\nsecond\rthird")]
        )
        let values = INI.parse(updated)
        XCTAssertEqual(INI.value(in: values, section: "ipmi", key: "password"), "first second third")
    }

    func testDecodesUTF16() {
        let text = "[ipmi]\nip=10.1.1.1\nuser=root\npassword=calvin\n"
        let data = text.data(using: .utf16LittleEndian)!
        let decoded = INI.decode(data)
        XCTAssertEqual(INI.value(in: INI.parse(decoded), section: "ipmi", key: "ip"), "10.1.1.1")
    }

    func testPreservesFirstValueOfAnEqualsSign() {
        let values = INI.parse("[ipmi]\npassword=a=b=c\n")
        XCTAssertEqual(INI.value(in: values, section: "ipmi", key: "password"), "a=b=c")
    }
}

final class ConfigStoreTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("dfc-config-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
        try super.tearDownWithError()
    }

    func testMissingFileReturnsWindowsDefaults() {
        let store = ConfigStore(directory: directory)
        XCTAssertFalse(store.exists)
        XCTAssertEqual(store.load(), .default)
        XCTAssertEqual(store.load().host, "192.168.1.100")
        XCTAssertEqual(store.load().user, "root")
        XCTAssertEqual(store.load().password, "calvin")
    }

    func testRoundTripAndPermissions() throws {
        let store = ConfigStore(directory: directory)
        let settings = IPMISettings(host: "10.20.30.40", user: "admin", password: "p@ss=word")
        try store.save(settings)

        XCTAssertTrue(store.exists)
        XCTAssertEqual(store.load(), settings)

        let attributes = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)
        let permissions = attributes[.posixPermissions] as? NSNumber
        XCTAssertEqual(permissions?.intValue, 0o600)

        let raw = try String(contentsOf: store.fileURL, encoding: .utf8)
        XCTAssertTrue(raw.contains("[ipmi]"))
        XCTAssertTrue(raw.contains("password=p@ss=word"))
    }

    func testReadsOptionalIPMIToolOverrideWithoutWritingIt() throws {
        try """
        [ipmi]
        ip=172.16.0.2
        user=root
        password=calvin
        ipmitool=/usr/local/bin/ipmitool
        """.write(to: directory.appendingPathComponent("config.ini"), atomically: true, encoding: .utf8)

        let store = ConfigStore(directory: directory)
        XCTAssertEqual(store.load().ipmitoolPath, "/usr/local/bin/ipmitool")

        try store.save(store.load())
        let raw = try String(contentsOf: store.fileURL, encoding: .utf8)
        XCTAssertTrue(raw.contains("ipmitool=/usr/local/bin/ipmitool"))
    }

    func testImportsLegacyConfigOnce() throws {
        let legacy = directory.appendingPathComponent("legacy-config.ini")
        try "[ipmi]\nip=192.168.0.50\nuser=root\npassword=legacy\n"
            .write(to: legacy, atomically: true, encoding: .utf8)

        let store = ConfigStore(directory: directory.appendingPathComponent("home", isDirectory: true))
        let imported = store.importLegacy(from: [legacy])
        XCTAssertEqual(imported, legacy)
        XCTAssertEqual(store.load().host, "192.168.0.50")
        XCTAssertEqual(store.load().password, "legacy")

        // A second import must not overwrite the existing config.
        XCTAssertNil(store.importLegacy(from: [legacy]))
    }

    func testEmptyValuesArePreserved() throws {
        let store = ConfigStore(directory: directory)
        try "[ipmi]\nip=\nuser=\npassword=\n"
            .write(to: store.fileURL, atomically: true, encoding: .utf8)
        let settings = store.load()
        XCTAssertEqual(settings.host, "")
        XCTAssertEqual(settings.user, "")
        XCTAssertEqual(settings.password, "")
    }
}
