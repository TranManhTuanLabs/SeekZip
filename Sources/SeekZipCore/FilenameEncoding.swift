import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif

/// Legacy ZIP filename-encoding detection.
///
/// ZIP stores entry names as raw bytes. Modern tools set the EFS
/// flag (general-purpose bit 11) and write UTF-8; older Windows
/// tools wrote the local codepage (Shift-JIS, GBK, Big5, EUC-KR,
/// CP1252, CP437) with no marker, so the names show as mojibake
/// anywhere else. 7-Zip can reinterpret the names with its
/// `-mcp=<codepage>` switch — this type only decides WHICH
/// codepage, by reading the raw name bytes from the central
/// directory and scoring each candidate's byte structure. The
/// decoding itself is always done by 7zz, never here, so a wrong
/// guess costs one relist, not corrupted names.
public enum FilenameEncoding {

    /// One selectable encoding: display name + the codepage
    /// number 7-Zip's `-mcp` switch expects.
    public struct Choice: Identifiable, Sendable {
        public let name: String
        public let codepage: Int
        public var id: Int { codepage }
    }

    /// Manual-override choices, in menu order.
    public static let choices: [Choice] = [
        Choice(name: "UTF-8", codepage: 65001),
        Choice(name: "Japanese (Shift-JIS)", codepage: 932),
        Choice(name: "Chinese Simplified (GBK)", codepage: 936),
        Choice(name: "Chinese Traditional (Big5)", codepage: 950),
        Choice(name: "Korean (EUC-KR)", codepage: 949),
        Choice(name: "Western (CP1252)", codepage: 1252),
        Choice(name: "DOS (CP437)", codepage: 437),
    ]

    public static func choice(forCodepage codepage: Int) -> Choice? {
        choices.first { $0.codepage == codepage }
    }

    /// Detect the filename codepage of a ZIP archive, or nil when
    /// no override is needed (EFS/UTF-8 names, pure ASCII, valid
    /// UTF-8, not a ZIP, or no candidate wins clearly). The user
    /// can always override manually in that case.
    public static func detectCodepage(archive: URL) -> Int? {
        guard let names = rawEntryNames(archive: archive) else { return nil }
        return detectCodepage(rawNames: names)
    }

    /// Detection over raw name byte strings (split out for tests).
    static func detectCodepage(rawNames: [[UInt8]]) -> Int? {
        let nonASCII = rawNames.flatMap { $0 }.filter { $0 >= 0x80 }
        guard !nonASCII.isEmpty else { return nil }
        // Valid UTF-8 across every name: leave the default alone.
        let allValidUTF8 = rawNames.allSatisfy {
            String(bytes: $0, encoding: .utf8) != nil
        }
        if allValidUTF8 { return nil }

        let scored = candidates.compactMap { candidate in
            score(candidate, rawNames: rawNames).map {
                (codepage: candidate.codepage, score: $0)
            }
        }.sorted { $0.score > $1.score }
        guard let best = scored.first, best.score > 0 else { return nil }
        // Require a clear winner; a tie means the bytes fit two
        // encodings equally well and guessing would be a coin flip.
        if scored.count > 1, scored[1].score >= best.score { return nil }
        return best.codepage
    }

    // MARK: - Candidate scoring by decoded plausibility

    /// Detection decodes the raw names under each candidate
    /// encoding (Foundation/CoreFoundation tables — the same
    /// tables 7zz's codepages map to) and scores how plausible
    /// the result looks: kana means Japanese, hangul means
    /// Korean, common han characters beat the rare-character
    /// gibberish a wrong CJK decoding produces, and private-use
    /// or box-drawing output is penalised. Byte structure alone
    /// cannot separate GBK/Big5/EUC-KR (their ranges overlap),
    /// which is why this scores the decoded text instead.
    private struct Candidate {
        let codepage: Int
        let encoding: String.Encoding
    }

    private static func cfEncoding(_ encoding: CFStringEncodings)
        -> String.Encoding {
        String.Encoding(rawValue:
            CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(encoding.rawValue)))
    }

    private static let candidates: [Candidate] = [
        Candidate(codepage: 932, encoding: .shiftJIS),
        Candidate(codepage: 936, encoding: cfEncoding(.GB_18030_2000)),
        Candidate(codepage: 950, encoding: cfEncoding(.big5)),
        Candidate(codepage: 949, encoding: cfEncoding(.EUC_KR)),
        Candidate(codepage: 1252, encoding: .windowsCP1252),
        Candidate(codepage: 437, encoding: cfEncoding(.dosLatinUS)),
    ]

    private static func score(_ candidate: Candidate,
                              rawNames: [[UInt8]]) -> Int? {
        var total = 0
        for name in rawNames {
            guard let decoded = String(bytes: name,
                                       encoding: candidate.encoding)
            else { return nil }
            for scalar in decoded.unicodeScalars {
                total += score(scalar, codepage: candidate.codepage)
            }
        }
        return total
    }

    private static func score(_ scalar: Unicode.Scalar,
                              codepage: Int) -> Int {
        let value = scalar.value
        switch value {
        case 0x00..<0x80:
            return 0 // ASCII is neutral in every candidate
        case 0x3040...0x30FF:
            return 6 // hiragana / katakana: Japanese
        case 0xFF66...0xFF9D:
            return 1 // halfwidth kana: weak signal, also gibberish
        case 0xAC00...0xD7A3:
            return 6 // hangul syllable: Korean
        case 0x4E00...0x9FFF:
            return hanScore(scalar, codepage: codepage)
        case 0xE000...0xF8FF, 0xFFFD:
            return -8 // private use / replacement: wrong decoding
        case 0x2500...0x259F:
            return -4 // box drawing: CP437 mojibake signature
        default:
            return scalar.properties.isAlphabetic ? 1 : -1
        }
    }

    private static func hanScore(_ scalar: Unicode.Scalar,
                                 codepage: Int) -> Int {
        var score = commonHan.contains(scalar) ? 5 : 1
        // Simplified-only characters support GBK and argue
        // against Big5, and vice versa for traditional-only.
        if simplifiedOnly.contains(scalar) {
            if codepage == 936 { score += 3 }
            if codepage == 950 { score -= 3 }
        }
        if traditionalOnly.contains(scalar) {
            if codepage == 950 { score += 3 }
            if codepage == 936 { score -= 3 }
        }
        return score
    }

    /// Most frequent han characters shared by simplified,
    /// traditional and Japanese usage (frequency-list staples).
    private static let commonHan: Set<Unicode.Scalar> = Set(
        ("的一是了我不人在他有这个上们来到时大地为子中你说生国年着就那和要她出也得里后自以会家可下而过天去能对小多然于心学么之都好看起发当没成只如事把还用第样道想作种开美总从无情己面最女但现前些所同日手又行意动方期它头经长儿回位分爱老因很给名法间斯知世什两次使身者被高已亲其进此话常与活正感见明问力理尔点文定本条只没结解问意建月公无系军很情者最立代想已通并提直题党程展五果料象员革位入常文总次品式活设及管特件长求老头基资边流路级少图山统接知较将组见计别她手角期根论运农指几九区强放决西被干做必战先回则任取据处队南给色光门即保治北造百规热领七海口东导器压志世金增争济阶油思术极交受联什认六共权收证改清己美再采转更单风切打白教速花带安场身车例真务具万每目至达走积示议声报斗完类八离华名确才科张信马节话米整空元况今集温传土许步群广石记需段研界拉林律叫且究观越织装影算低持音众书布复容儿须际商非验连断深难近矿千周委素技备半办青省列习响约支般史感劳便团往酸历市克何除消构府称太准精值号率族维划选标写存候毛亲快效斯院查江型眼王按格养易置派层片始却专状育厂京识适属圆包火住调满县局照参红细引听该铁价严龙飞").unicodeScalars)

    /// Characters that exist only in simplified Chinese.
    private static let simplifiedOnly: Set<Unicode.Scalar> = Set(
        ("这国时学习资料汉语简体字书读写听说话语词问题经济社会发展实现应变关门开关闭问题总书记认识证讲设计计划议论讨让给红绿蓝黄黑白长短高低远近进退买卖爱国华人万亿两点钟线网电电脑手机车马龙鸟鱼鸡鸭鹅猫狗猪牛羊").unicodeScalars)

    /// Characters that exist only in traditional Chinese
    /// (several are also everyday Japanese kanji).
    private static let traditionalOnly: Set<Unicode.Scalar> = Set(
        ("這國時學習資料漢語繁體字書讀寫聽說話語詞問題經濟社會發展實現應變關門開關閉總書記認識證講設計計劃議論討讓給紅綠藍黃長遠進退買賣愛華萬億兩點鐘線網電腦手機車馬龍鳥魚雞鴨鵝貓豬牛羊").unicodeScalars)

    // MARK: - ZIP central directory

    /// Raw entry-name bytes from the ZIP central directory, or nil
    /// when the file is not a plain (non-ZIP64) ZIP or any name
    /// carries the EFS UTF-8 flag. Only the tail of the file is
    /// read: the end-of-central-directory record sits in the last
    /// 64 KB, the directory itself right before it.
    static func rawEntryNames(archive: URL) -> [[UInt8]]? {
        guard let handle = try? FileHandle(forReadingFrom: archive) else {
            return nil
        }
        defer { try? handle.close() }
        guard let fileSize = try? handle.seekToEnd(), fileSize >= 22 else {
            return nil
        }
        let tailLength = min(fileSize, 65_557)
        try? handle.seek(toOffset: fileSize - tailLength)
        guard let tail = try? handle.readToEnd(), tail.count == Int(tailLength)
        else { return nil }
        let bytes = [UInt8](tail)

        // Find the EOCD record (signature PK\x05\x06), scanning
        // backwards so a comment containing the signature loses.
        var eocd: Int? = nil
        var i = bytes.count - 22
        while i >= 0 {
            if bytes[i] == 0x50, bytes[i + 1] == 0x4B,
               bytes[i + 2] == 0x05, bytes[i + 3] == 0x06 {
                eocd = i
                break
            }
            i -= 1
        }
        guard let eocd else { return nil }
        func u16(_ offset: Int) -> Int {
            Int(bytes[offset]) | Int(bytes[offset + 1]) << 8
        }
        func u32(_ offset: Int) -> Int {
            Int(bytes[offset]) | Int(bytes[offset + 1]) << 8
                | Int(bytes[offset + 2]) << 16 | Int(bytes[offset + 3]) << 24
        }
        let entryCount = u16(eocd + 10)
        let directorySize = u32(eocd + 12)
        let directoryOffset = u32(eocd + 16)
        // ZIP64 sentinels: detection gives up, manual override stays.
        guard entryCount != 0xFFFF, directorySize != 0xFFFF_FFFF,
              directoryOffset != 0xFFFF_FFFF else { return nil }

        try? handle.seek(toOffset: UInt64(directoryOffset))
        guard let directory = try? handle.read(upToCount: directorySize),
              directory.count == directorySize else { return nil }
        let dir = [UInt8](directory)
        func dirU16(_ offset: Int) -> Int {
            Int(dir[offset]) | Int(dir[offset + 1]) << 8
        }

        var names: [[UInt8]] = []
        var offset = 0
        for _ in 0..<entryCount {
            guard offset + 46 <= dir.count,
                  dir[offset] == 0x50, dir[offset + 1] == 0x4B,
                  dir[offset + 2] == 0x01, dir[offset + 3] == 0x02
            else { return nil }
            let flags = dirU16(offset + 8)
            // EFS flag: names are UTF-8, no detection needed.
            if flags & 0x0800 != 0 { return nil }
            let nameLength = dirU16(offset + 28)
            let extraLength = dirU16(offset + 30)
            let commentLength = dirU16(offset + 32)
            let nameStart = offset + 46
            guard nameStart + nameLength <= dir.count else { return nil }
            names.append(Array(dir[nameStart..<nameStart + nameLength]))
            offset = nameStart + nameLength + extraLength + commentLength
        }
        return names
    }
}
