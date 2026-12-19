import XCTest
@testable import SeekZipCore

final class ExtractConflictsTests: XCTestCase {
    private func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    // Scan: file collisions only; dir-onto-dir merges, selected
    // directory covers its subtree, unselected entries ignored.
    func testScanFindsFileConflictsOnly() throws {
        let dest = try tempDir()
        try write("old", to: dest.appendingPathComponent("hello.txt"))
        try write("old", to: dest.appendingPathComponent("dir/inner.txt"))
        try FileManager.default.createDirectory(
            at: dest.appendingPathComponent("empty"), withIntermediateDirectories: true)
        let entries = [
            ArchiveEntry(path: "hello.txt"),
            ArchiveEntry(path: "dir", isDirectory: true),
            ArchiveEntry(path: "dir/inner.txt"),
            ArchiveEntry(path: "dir/other.txt"),
            ArchiveEntry(path: "empty", isDirectory: true),
            ArchiveEntry(path: "fresh.txt"),
        ]
        XCTAssertEqual(
            ExtractConflicts.scan(entries: entries, selected: nil, destination: dest),
            ["dir/inner.txt", "hello.txt"])
        XCTAssertEqual(
            ExtractConflicts.scan(entries: entries, selected: ["dir"], destination: dest),
            ["dir/inner.txt"])
        XCTAssertEqual(
            ExtractConflicts.scan(entries: entries, selected: ["fresh.txt"], destination: dest),
            [])
    }

    // Directory entry landing on an existing file is a conflict.
    func testScanDirectoryOntoFile() throws {
        let dest = try tempDir()
        try write("old", to: dest.appendingPathComponent("thing"))
        let entries = [ArchiveEntry(path: "thing", isDirectory: true)]
        XCTAssertEqual(
            ExtractConflicts.scan(entries: entries, selected: nil, destination: dest),
            ["thing"])
    }

    // Finder-style numbering, with and without extension.
    func testKeepBothURL() throws {
        let dest = try tempDir()
        try write("a", to: dest.appendingPathComponent("name.txt"))
        XCTAssertEqual(
            ExtractConflicts.keepBothURL(for: dest.appendingPathComponent("name.txt"))
                .lastPathComponent,
            "name 2.txt")
        try write("b", to: dest.appendingPathComponent("name 2.txt"))
        XCTAssertEqual(
            ExtractConflicts.keepBothURL(for: dest.appendingPathComponent("name.txt"))
                .lastPathComponent,
            "name 3.txt")
        try write("c", to: dest.appendingPathComponent("README"))
        XCTAssertEqual(
            ExtractConflicts.keepBothURL(for: dest.appendingPathComponent("README"))
                .lastPathComponent,
            "README 2")
    }

    /// Fake 7zz: lists hello.txt + dir/inner.txt, extracts both
    /// with content "new" into the -o staging directory.
    private func makeFake7zz() throws -> URL {
        let dir = try tempDir()
        let script = dir.appendingPathComponent("fake7zz")
        let text = """
        #!/bin/sh
        cmd="$1"; shift
        if [ "$cmd" = "l" ]; then
          printf '7-Zip (z) 24.09\\n\\nListing archive: a.zip\\n\\n--\\nPath = a.zip\\nType = zip\\nPhysical Size = 10\\n\\n----------\\nPath = hello.txt\\nFolder = -\\nSize = 3\\n\\nPath = dir\\nFolder = +\\nSize = 0\\n\\nPath = dir/inner.txt\\nFolder = -\\nSize = 3\\n\\n'
          exit 0
        fi
        if [ "$cmd" = "x" ]; then
          dest=""
          for a in "$@"; do case "$a" in -o*) dest="${a#-o}";; esac; done
          mkdir -p "$dest/dir"
          printf 'new' > "$dest/hello.txt"
          printf 'new' > "$dest/dir/inner.txt"
          exit 0
        fi
        exit 0
        """
        try text.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: script.path)
        return script
    }

    // KeepBoth lands a numbered copy, Skip leaves the old file,
    // no decision replaces — all in one extract.
    func testExtractHonoursResolutions() throws {
        let dest = try tempDir()
        try write("old", to: dest.appendingPathComponent("hello.txt"))
        try write("old", to: dest.appendingPathComponent("dir/inner.txt"))
        let engine = try SevenZipEngine(binaryPath: try makeFake7zz().path)
        try engine.extract(
            archive: URL(fileURLWithPath: "/tmp/a.zip"), to: dest,
            conflictResolutions: ["hello.txt": .keepBoth, "dir/inner.txt": .skip])
        let read = { (name: String) in
            try? String(contentsOf: dest.appendingPathComponent(name), encoding: .utf8)
        }
        XCTAssertEqual(read("hello.txt"), "old")
        XCTAssertEqual(read("hello 2.txt"), "new")
        XCTAssertEqual(read("dir/inner.txt"), "old")
    }

    // No decisions: historical replace behaviour.
    func testExtractDefaultReplaces() throws {
        let dest = try tempDir()
        try write("old", to: dest.appendingPathComponent("hello.txt"))
        let engine = try SevenZipEngine(binaryPath: try makeFake7zz().path)
        try engine.extract(archive: URL(fileURLWithPath: "/tmp/a.zip"), to: dest)
        XCTAssertEqual(
            try String(contentsOf: dest.appendingPathComponent("hello.txt"),
                       encoding: .utf8),
            "new")
    }
}
