import XCTest
@testable import SeekZipCore

/// Filename-encoding detection + smart-extraction decisions.
/// Byte samples are real encoded names:
/// - Shift-JIS 日本語 = 93 FA 96 7B 8C EA
/// - GBK 中文文件 = D6 D0 CE C4 CE C4 BC FE
/// - Big5 繁體中文 = C1 63 C5 E9 A4 A4 A4 E5
/// - EUC-KR 한국어 = C7 D1 B1 B9 BE EE
final class FilenameEncodingTests: XCTestCase {

    func testDetectsShiftJIS() {
        let names: [[UInt8]] = [
            [0x93, 0xFA, 0x96, 0x7B, 0x8C, 0xEA] + Array(".txt".utf8),
        ]
        XCTAssertEqual(FilenameEncoding.detectCodepage(rawNames: names), 932)
    }

    func testDetectsGBK() {
        let names: [[UInt8]] = [
            [0xD6, 0xD0, 0xCE, 0xC4, 0xCE, 0xC4, 0xBC, 0xFE] + Array(".txt".utf8),
        ]
        XCTAssertEqual(FilenameEncoding.detectCodepage(rawNames: names), 936)
    }

    func testDetectsBig5() {
        let names: [[UInt8]] = [
            [0xC1, 0x63, 0xC5, 0xE9, 0xA4, 0xA4, 0xA4, 0xE5] + Array(".txt".utf8),
        ]
        XCTAssertEqual(FilenameEncoding.detectCodepage(rawNames: names), 950)
    }

    func testDetectsEUCKR() {
        let names: [[UInt8]] = [
            [0xC7, 0xD1, 0xB1, 0xB9, 0xBE, 0xEE] + Array(".txt".utf8),
        ]
        XCTAssertEqual(FilenameEncoding.detectCodepage(rawNames: names), 949)
    }

    func testASCIIAndUTF8NeedNoOverride() {
        XCTAssertNil(FilenameEncoding.detectCodepage(
            rawNames: [Array("readme.txt".utf8)]))
        // Vietnamese UTF-8 name: valid UTF-8, leave default alone.
        XCTAssertNil(FilenameEncoding.detectCodepage(
            rawNames: [Array("tài liệu.txt".utf8)]))
    }

    func testCentralDirectoryParsing() throws {
        // Minimal ZIP: one stored entry, name in Shift-JIS bytes,
        // no EFS flag. Built by hand so the test needs no fixture.
        let name: [UInt8] = [0x93, 0xFA, 0x96, 0x7B] + Array(".txt".utf8)
        var zip: [UInt8] = []
        func append16(_ value: Int) {
            zip.append(UInt8(value & 0xFF))
            zip.append(UInt8((value >> 8) & 0xFF))
        }
        func append32(_ value: Int) {
            append16(value & 0xFFFF)
            append16((value >> 16) & 0xFFFF)
        }
        // Local header + 3 data bytes.
        append32(0x04034B50); append16(20); append16(0); append16(0)
        append16(0); append16(0); append32(0); append32(3); append32(3)
        append16(name.count); append16(0)
        zip.append(contentsOf: name)
        zip.append(contentsOf: Array("abc".utf8))
        // Central directory.
        let directoryOffset = zip.count
        append32(0x02014B50); append16(20); append16(20); append16(0)
        append16(0); append16(0); append16(0); append32(0); append32(3)
        append32(3); append16(name.count); append16(0); append16(0)
        append16(0); append16(0); append32(0); append32(0)
        zip.append(contentsOf: name)
        let directorySize = zip.count - directoryOffset
        // EOCD.
        append32(0x06054B50); append16(0); append16(0); append16(1)
        append16(1); append32(directorySize); append32(directoryOffset)
        append16(0)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("seekzip-encoding-test.zip")
        try Data(zip).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(FilenameEncoding.detectCodepage(archive: url), 932)
    }
}

final class SmartExtractionTests: XCTestCase {

    private let destination = URL(fileURLWithPath: "/tmp/out")

    func testManyTopLevelItemsGetWrapperFolder() {
        let entries = [ArchiveEntry(path: "a.txt"),
                       ArchiveEntry(path: "b.txt")]
        let target = SmartExtraction.targetFolder(
            archive: URL(fileURLWithPath: "/tmp/photos.zip"),
            entries: entries, destination: destination)
        XCTAssertEqual(target?.lastPathComponent, "photos")
    }

    func testSingleTopLevelFolderExtractsAsIs() {
        let entries = [ArchiveEntry(path: "photos/", isDirectory: true),
                       ArchiveEntry(path: "photos/a.jpg")]
        XCTAssertNil(SmartExtraction.targetFolder(
            archive: URL(fileURLWithPath: "/tmp/photos.zip"),
            entries: entries, destination: destination))
    }

    func testSingleFileNamedLikeArchiveExtractsAsIs() {
        let entries = [ArchiveEntry(path: "report.pdf")]
        XCTAssertNil(SmartExtraction.targetFolder(
            archive: URL(fileURLWithPath: "/tmp/report.zip"),
            entries: entries, destination: destination))
    }

    func testSingleDifferentlyNamedFileGetsWrapper() {
        let entries = [ArchiveEntry(path: "IMG_0001.jpg")]
        let target = SmartExtraction.targetFolder(
            archive: URL(fileURLWithPath: "/tmp/holiday.zip"),
            entries: entries, destination: destination)
        XCTAssertEqual(target?.lastPathComponent, "holiday")
    }
}
