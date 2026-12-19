import Foundation

/// What to do when an extracted entry would land on an existing
/// file (redesign item 7). Absent a decision, extraction keeps the
/// historical behaviour: replace (`7zz -y` semantics).
public enum ConflictResolution: String, Codable, Sendable, CaseIterable {
    /// Keep both: the extracted file lands next to the existing
    /// one with a Finder-style numbered name ("name 2.ext").
    case keepBoth
    /// Replace the existing file with the extracted one.
    case replace
    /// Skip the entry; the existing file stays untouched.
    case skip
}

/// Name-conflict handling for extraction: find collisions before
/// extracting (so the UI can ask), and name the keep-both copy.
public enum ExtractConflicts {
    /// Relative paths (inside the archive) whose extraction into
    /// `destination` would collide with something already there.
    /// Directory-onto-directory merges and is not a conflict;
    /// file-onto-anything and directory-onto-file are. `selected`
    /// nil means the whole archive; a selected directory covers
    /// its whole subtree.
    public static func scan(entries: [ArchiveEntry], selected: [String]?,
                            destination: URL) -> [String] {
        let fm = FileManager.default
        func wanted(_ entry: ArchiveEntry) -> Bool {
            guard let selected else { return true }
            return selected.contains { entry.path == $0 || entry.path.hasPrefix($0 + "/") }
        }
        var conflicts: [String] = []
        for entry in entries where wanted(entry) {
            let target = destination.appendingPathComponent(entry.path)
            // Attributes, not fileExists: a dangling symlink at the
            // target is still a collision (matches moveIntoPlace).
            guard let attrs = try? fm.attributesOfItem(atPath: target.path) else { continue }
            let targetIsDir = (attrs[.type] as? FileAttributeType) == .typeDirectory
            if entry.isDirectory && targetIsDir { continue }
            conflicts.append(entry.path)
        }
        return conflicts.sorted()
    }

    /// Finder-style numbered sibling for keep-both: "name.ext" ->
    /// "name 2.ext", then "name 3.ext", … until the name is free.
    public static func keepBothURL(for target: URL) -> URL {
        let fm = FileManager.default
        let dir = target.deletingLastPathComponent()
        let ext = target.pathExtension
        let stem = target.deletingPathExtension().lastPathComponent
        var n = 2
        while true {
            let name = ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)"
            let candidate = dir.appendingPathComponent(name)
            if (try? fm.attributesOfItem(atPath: candidate.path)) == nil {
                return candidate
            }
            n += 1
        }
    }
}
