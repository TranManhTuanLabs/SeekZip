import XCTest
@testable import SeekZipCore

final class ArchiveBrowsingTests: XCTestCase {
    private let entries = [
        ArchiveEntry(path: "readme.txt"),
        ArchiveEntry(path: "src", isDirectory: true),
        ArchiveEntry(path: "src/main.swift"),
        ArchiveEntry(path: "src/util/helpers.swift"),
        ArchiveEntry(path: "docs/guide/intro.md"),
        ArchiveEntry(path: "docs/guide/setup.md"),
    ]

    // Root: files + explicit folder + synthesised folder (docs has
    // no explicit directory entry), no duplicates, no deep rows.
    func testRootChildren() {
        let paths = ArchiveBrowsing.children(of: "", in: entries).map(\.path)
        XCTAssertEqual(Set(paths), ["readme.txt", "src", "docs"])
    }

    // Inside src: direct file + synthesised util folder.
    func testFolderChildren() {
        let children = ArchiveBrowsing.children(of: "src", in: entries)
        XCTAssertEqual(Set(children.map(\.path)), ["src/main.swift", "src/util"])
        XCTAssertTrue(children.first { $0.path == "src/util" }?.isDirectory ?? false)
    }

    // Deep folder with only files.
    func testDeepChildren() {
        let paths = ArchiveBrowsing.children(of: "docs/guide", in: entries).map(\.path)
        XCTAssertEqual(Set(paths), ["docs/guide/intro.md", "docs/guide/setup.md"])
    }

    // Unknown folder browses empty, never crashes.
    func testUnknownFolder() {
        XCTAssertTrue(ArchiveBrowsing.children(of: "nope", in: entries).isEmpty)
    }

    func testCrumbsAndParent() {
        XCTAssertEqual(ArchiveBrowsing.crumbs(for: ""), [])
        XCTAssertEqual(ArchiveBrowsing.crumbs(for: "a/b/c"), ["a", "a/b", "a/b/c"])
        XCTAssertEqual(ArchiveBrowsing.parent(of: "a/b/c"), "a/b")
        XCTAssertEqual(ArchiveBrowsing.parent(of: "a"), "")
        XCTAssertEqual(ArchiveBrowsing.parent(of: ""), "")
    }
}
