import Foundation

/// Smart extraction decision: whether a whole-archive extract
/// should land in a folder named after the archive instead of
/// spilling loose items into the destination.
///
/// The rule (BetterZip / WinRAR "smart" behaviour): when the
/// archive's top level holds more than one item, or a single file
/// whose name differs from the archive's, extract into
/// `<destination>/<archive name>/`. A single top-level folder (or
/// a single file already named like the archive) extracts as-is —
/// wrapping it again would only add a redundant level.
public enum SmartExtraction {

    /// The folder to extract into, or nil to extract directly
    /// into `destination`.
    public static func targetFolder(archive: URL, entries: [ArchiveEntry],
                                    destination: URL) -> URL? {
        let topLevel = Set(entries.compactMap { entry -> String? in
            let first = entry.path.split(separator: "/").first
            return first.map(String.init)
        })
        guard !topLevel.isEmpty else { return nil }
        let archiveName = archive.deletingPathExtension().lastPathComponent
        if topLevel.count == 1, let only = topLevel.first {
            // Single folder, or single file already carrying the
            // archive's name: no wrapper needed.
            let onlyBase = (only as NSString).deletingPathExtension
            if onlyBase == archiveName { return nil }
            let isFolder = entries.contains {
                $0.path == only && $0.isDirectory
            } || entries.contains { $0.path.hasPrefix(only + "/") }
            if isFolder { return nil }
        }
        return destination.appendingPathComponent(archiveName, isDirectory: true)
    }
}
