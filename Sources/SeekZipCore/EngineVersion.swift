import Foundation

/// Engine version helpers for Settings → Engines: read the bundled
/// 7zz version from its banner and compare it with the latest 7-Zip
/// release. Display/check only — the engine itself is never
/// downloaded in-app; a new engine ships with a SeekZip update.
public enum EngineVersion {
    /// Extract the version from a 7zz banner line, e.g.
    /// "7-Zip (z) 26.06 (arm64) : Copyright ..." -> "26.06".
    /// Returns nil when no version number follows "7-Zip".
    public static func parseBanner(_ text: String) -> String? {
        guard let marker = text.range(of: "7-Zip") else { return nil }
        let rest = text[marker.upperBound...]
        // Skip anything between "7-Zip" and the version (" (z) " etc.),
        // then read the dotted number itself.
        guard let digit = rest.firstIndex(where: { $0.isNumber }) else { return nil }
        var version = ""
        for ch in rest[digit...] {
            if ch.isNumber || ch == "." { version.append(ch) } else { break }
        }
        while version.hasSuffix(".") { version.removeLast() }
        return version.isEmpty ? nil : version
    }

    /// True when `candidate` is a newer dotted version than `current`
    /// ("26.07" > "26.06", "27.00" > "26.99"). Missing parts count as 0.
    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}

extension SevenZipEngine {
    /// Version of the bundled 7zz binary, probed by running it with
    /// no arguments and parsing the banner. Nil when the probe fails.
    public func engineVersion() -> String? {
        let process = Process()
        process.executableURL = binaryURL
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return nil }
        // Banner + usage is small; reading to EOF also waits for exit.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return EngineVersion.parseBanner(String(decoding: data, as: UTF8.self))
    }
}
