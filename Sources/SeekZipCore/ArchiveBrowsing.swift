import Foundation

/// Folder browsing inside an archive (redesign item 3): the direct
/// children of one folder, synthesising folder rows for archives
/// that carry no explicit directory entries.
public enum ArchiveBrowsing {
    /// Direct children of `folder` ("" = archive root, otherwise
    /// "a/b" without trailing slash). A child folder with no
    /// explicit directory entry is synthesised from the paths
    /// under it, so every archive browses the same way.
    public static func children(of folder: String,
                                in entries: [ArchiveEntry]) -> [ArchiveEntry] {
        let prefix = folder.isEmpty ? "" : folder + "/"
        var result: [ArchiveEntry] = []
        var seen = Set<String>()
        for entry in entries {
            guard entry.path.hasPrefix(prefix) else { continue }
            let rest = String(entry.path.dropFirst(prefix.count))
            guard !rest.isEmpty else { continue }
            if let slash = rest.firstIndex(of: "/") {
                // Deeper entry: its first component is a child
                // folder, explicit entry or not.
                let childPath = prefix + String(rest[..<slash])
                if seen.insert(childPath).inserted {
                    result.append(ArchiveEntry(path: childPath, isDirectory: true))
                }
            } else if seen.insert(entry.path).inserted {
                // Direct child. An explicit directory entry may
                // arrive after a synthesised one for the same path;
                // the first row wins and they render identically.
                result.append(entry)
            }
        }
        return result
    }

    /// Breadcrumb crumbs for `folder`: ["a", "a/b"] for "a/b",
    /// empty at the root. Each crumb is a navigable folder path.
    public static func crumbs(for folder: String) -> [String] {
        guard !folder.isEmpty else { return [] }
        let parts = folder.split(separator: "/").map(String.init)
        return parts.indices.map { parts[...$0].joined(separator: "/") }
    }

    /// Parent folder of `folder` ("" for a top-level folder).
    public static func parent(of folder: String) -> String {
        guard let slash = folder.lastIndex(of: "/") else { return "" }
        return String(folder[..<slash])
    }
}
