import SwiftUI
import UniformTypeIdentifiers
import QuickLookUI
import SeekZipCore

// SeekZipApp — SwiftUI frontend skeleton (v0.1).
// Open an archive → browse its entries → extract selected.
// Preview, tabs, queue and Finder extensions land in later milestones;
// all real work goes through SeekZipCore so the GUI stays thin.
//
// M5 edit wiring (code only — NOT compiled by SwiftPM yet: it needs
// full Xcode for SwiftUIMacros, and the M7 Xcode project is where this
// file first builds): Add/Remove/Rename/Convert/Verify call the core
// edit operations (temp-copy + atomic replace, per-entry CRC verify),
// and the list shows each entry's CRC from the listing. Passwords come
// from the Keychain store when the user saved them; the CLI/MCP use
// SEEKZIP_PASSWORD or the stored password, never a `-p` argument.
//
// M6 engine wiring (code only, same caveat): `EngineSettings` holds
// the default engine and per-format overrides in UserDefaults (the
// Quick Look / Finder extensions read the same keys in M7); listings
// go through the router (7zz first, XAD fallback), the status line
// shows which engine handled the archive, and Convert uses the
// router so a legacy archive (e.g. StuffIt) can be the source.
// Preview and edits stay on 7zz (entry streaming and writing are
// 7zz-only — XAD is extraction-only).

/// M7: opening an archive from Finder (double-click, or the Finder
/// Sync extension's "Open with SeekZip") delivers its URL through the
/// app delegate; the browser picks it up via notification.
final class SeekZipAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Remember window size/position across launches.
        DispatchQueue.main.async {
            NSApp.windows.first?.setFrameAutosaveName("SeekZipMainWindow")
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        NotificationCenter.default.post(name: .seekZipOpenArchive, object: url)
    }
}

extension Notification.Name {
    static let seekZipOpenArchive = Notification.Name("seekzip.openArchive")
    /// Menu-bar commands (see `SeekZipApp.commands`): the App struct
    /// posts these; BrowserView performs them. Same pattern as the
    /// Finder-open notification above — the menu lives outside the
    /// view, so notifications are the thinnest bridge.
    static let seekZipOpenArchiveRequest = Notification.Name("seekzip.openArchiveRequest")
    static let seekZipNewArchiveRequest = Notification.Name("seekzip.newArchiveRequest")
    static let seekZipExtractSelectedRequest = Notification.Name("seekzip.extractSelectedRequest")
    static let seekZipVerifyRequest = Notification.Name("seekzip.verifyRequest")
    static let seekZipConvertRequest = Notification.Name("seekzip.convertRequest")
    static let seekZipAddFilesRequest = Notification.Name("seekzip.addFilesRequest")
    static let seekZipRemoveSelectedRequest = Notification.Name("seekzip.removeSelectedRequest")
    static let seekZipQuickLookRequest = Notification.Name("seekzip.quickLookRequest")
    static let seekZipExtractAllRequest = Notification.Name("seekzip.extractAllRequest")
    static let seekZipToggleInspectorRequest = Notification.Name("seekzip.toggleInspectorRequest")
    static let seekZipCommandPaletteRequest = Notification.Name("seekzip.commandPaletteRequest")
}

@main
struct SeekZipApp: App {
    @NSApplicationDelegateAdaptor(SeekZipAppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            BrowserView()
        }
        .windowStyle(.titleBar)
        // The window keeps a fixed default size and never grows
        // with its content: a long list or queue used to stretch it
        // until the bottom controls fell off-screen. The file list
        // itself already scrolls inside; this caps the window.
        .defaultSize(width: 900, height: 600)
        .windowResizability(.contentMinSize)
        // Menu bar (HIG: the menu is the primary discovery mechanism
        // — users look there before anywhere else). Before this, the
        // app had no commands at all and the status line's "⌘O" was
        // a lie. ⌘N stays "New Window" (SwiftUI default), so New
        // Archive takes ⌘⇧N, the usual "New <thing>" slot.
        .commands {
            CommandGroup(before: .newItem) {
                Button("Open Archive…") {
                    NotificationCenter.default.post(name: .seekZipOpenArchiveRequest, object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
                Button("New Archive…") {
                    NotificationCenter.default.post(name: .seekZipNewArchiveRequest, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandMenu("Archive") {
                Button("Extract Selected") {
                    NotificationCenter.default.post(name: .seekZipExtractSelectedRequest, object: nil)
                }
                .keyboardShortcut("e", modifiers: .command)
                Button("Extract All") {
                    NotificationCenter.default.post(name: .seekZipExtractAllRequest, object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Quick Look") {
                    NotificationCenter.default.post(name: .seekZipQuickLookRequest, object: nil)
                }
                Button("Add Files…") {
                    NotificationCenter.default.post(name: .seekZipAddFilesRequest, object: nil)
                }
                Divider()
                Button("Verify") {
                    NotificationCenter.default.post(name: .seekZipVerifyRequest, object: nil)
                }
                Button("Convert…") {
                    NotificationCenter.default.post(name: .seekZipConvertRequest, object: nil)
                }
                Divider()
                Button("Remove Selected", role: .destructive) {
                    NotificationCenter.default.post(name: .seekZipRemoveSelectedRequest, object: nil)
                }
            }
            CommandGroup(after: .toolbar) {
                Button("Command Palette…") {
                    NotificationCenter.default.post(name: .seekZipCommandPaletteRequest, object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)
            }
            CommandGroup(after: .sidebar) {
                Button("Show/Hide Inspector") {
                    NotificationCenter.default.post(name: .seekZipToggleInspectorRequest, object: nil)
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
            }
        }
    }
}

/// M6: engine settings (code only — NOT compiled by SwiftPM yet).
/// The default engine and per-format overrides live in the App Group
/// shared defaults (M7), so the app and its extensions share one
/// source of truth (the Quick Look / Finder extensions read the same
/// keys); without a packaged App Group (development builds) they fall
/// back to the standard defaults. The group itself must be created in
/// the Apple Developer account first — see `docs/RELEASE.md`.
final class EngineSettings: ObservableObject {
    static let shared = EngineSettings()

    /// Shared defaults: the App Group suite when available, plain
    /// standard defaults otherwise.
    private static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: SeekZipAppGroup.suiteName) ?? .standard
    }

    /// Legacy formats the settings sheet offers an override for.
    static let overridableFormats = [
        "sit", "sitx", "arj", "lzh", "zoo", "arc", "cpt", "dd", "pit", "ace",
    ]

    @Published var defaultEngine: EngineSelection {
        didSet { Self.sharedDefaults.set(defaultEngine.rawValue, forKey: SeekZipAppGroup.defaultEngineKey) }
    }
    @Published var formatOverrides: [String: EngineID] {
        didSet {
            Self.sharedDefaults.set(formatOverrides.mapValues(\.rawValue),
                                      forKey: SeekZipAppGroup.formatOverridesKey)
        }
    }

    init() {
        let rawDefault = Self.sharedDefaults.string(forKey: SeekZipAppGroup.defaultEngineKey)
            ?? EngineSelection.auto.rawValue
        self.defaultEngine = EngineSelection(rawValue: rawDefault) ?? .auto
        let rawOverrides = Self.sharedDefaults.dictionary(forKey: SeekZipAppGroup.formatOverridesKey)
            as? [String: String] ?? [:]
        self.formatOverrides = rawOverrides.compactMapValues { EngineID(rawValue: $0) }
    }

    /// A router wired with these settings (fresh each call — cheap).
    func makeRouter() -> EngineRouter? {
        guard let sevenZip = try? SevenZipEngine() else { return nil }
        let router = EngineRouter(sevenZip: sevenZip, xad: XADMasterEngine())
        router.defaultSelection = defaultEngine
        router.overrides = formatOverrides
        return router
    }
}

/// M6: engine settings sheet (code only). Default-engine picker plus
/// one override row per legacy format; "Automatic" in a row means "no
/// override — follow the default".
struct EngineSettingsView: View {
    @ObservedObject var settings: EngineSettings
    // Bundled engine version + latest-release check state.
    @State private var bundledVersion: String?
    @State private var checkResult: String?
    @State private var checkIsUpdate = false
    @State private var checking = false

    var body: some View {
        Form {
            Section("Engine version") {
                HStack {
                    Text("Bundled 7-Zip engine")
                    Spacer()
                    Text(bundledVersion ?? "—")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button("Check for new engine version") { checkLatest() }
                        .disabled(checking)
                    if checking { ProgressView().controlSize(.small) }
                    Spacer()
                    // Manual check: the official release list in the browser.
                    Button("View 7-Zip releases") {
                        NSWorkspace.shared.open(URL(string: "https://github.com/ip7z/7zip/releases")!)
                    }
                }
                if let checkResult {
                    Text(checkResult)
                        .font(.caption)
                        .foregroundStyle(checkIsUpdate ? .orange : .secondary)
                }
                Text("Engine updates ship with SeekZip updates — SeekZip never downloads engine code by itself.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Default engine") {
                Picker("Engine", selection: $settings.defaultEngine) {
                    Text("Automatic (7zz first, XAD fallback)").tag(EngineSelection.auto)
                    Text("7-Zip (7zz)").tag(EngineSelection.sevenZip)
                    Text("XADMaster (lsar/unar)").tag(EngineSelection.xad)
                }
                .pickerStyle(.radioGroup)
                Text("Automatic tries 7zz first and falls back to XAD when 7zz fails or returns nothing. Legacy formats (StuffIt, Zoo, …) go to XAD first.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Per-format override") {
                ForEach(EngineSettings.overridableFormats, id: \.self) { format in
                    Picker(format.uppercased(), selection: binding(for: format)) {
                        Text("Automatic").tag(nil as EngineID?)
                        Text("7zz").tag(EngineID.sevenZip as EngineID?)
                        Text("xad").tag(EngineID.xad as EngineID?)
                    }
                }
                Button("Reset overrides") { settings.formatOverrides = [:] }
            }
        }
        .onAppear { probeBundledVersion() }
    }

    /// Probe the bundled 7zz version off the main thread.
    private func probeBundledVersion() {
        guard bundledVersion == nil else { return }
        Task.detached(priority: .utility) {
            let engine = try? SevenZipEngine()
            let version = engine?.engineVersion()
            await MainActor.run { bundledVersion = version ?? "Unknown" }
        }
    }

    /// Check the latest 7-Zip release and compare with the bundled
    /// engine. Read-only: nothing is downloaded or installed.
    private func checkLatest() {
        checking = true
        checkResult = nil
        Task {
            let latest = await Self.fetchLatestEngineVersion()
            await MainActor.run {
                checking = false
                guard let latest else {
                    checkIsUpdate = false
                    checkResult = "Could not check for a new engine version. Check your connection and try again."
                    return
                }
                if let bundledVersion, EngineVersion.isNewer(latest, than: bundledVersion) {
                    checkIsUpdate = true
                    checkResult = "7-Zip \(latest) is available (bundled: \(bundledVersion)). It will arrive with a SeekZip update — update SeekZip to get the new engine."
                } else {
                    checkIsUpdate = false
                    checkResult = "The bundled engine is up to date (latest 7-Zip release: \(latest))."
                }
            }
        }
    }

    /// Latest 7-Zip release tag from the official ip7z GitHub repo.
    private static func fetchLatestEngineVersion() async -> String? {
        guard let url = URL(string: "https://api.github.com/repos/ip7z/7zip/releases/latest") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("SeekZip", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { return nil }
        return tag
    }

    private func binding(for format: String) -> Binding<EngineID?> {
        Binding(
            get: { settings.formatOverrides[format] },
            set: { newValue in
                if let newValue { settings.formatOverrides[format] = newValue }
                else { settings.formatOverrides.removeValue(forKey: format) }
            })
    }
}

/// Settings sheet: engine settings plus About (app version + GitHub link).
/// Settings → Finder: whether the Finder extension is enabled, and
/// how to turn it on. The extension writes a heartbeat (last seen)
/// to the App Group defaults whenever it starts; a missing heartbeat
/// means it has never run — either it is disabled, or the user has
/// not opened a Finder window since enabling it.
struct FinderSettingsView: View {
    @State private var lastSeen: Date?
    @State private var isDefaultForZip = false
    @State private var defaultStatus: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: lastSeen == nil ? "exclamationmark.circle" : "checkmark.circle.fill")
                    .foregroundStyle(lastSeen == nil ? .orange : .green)
                if let lastSeen {
                    Text("Extension is enabled — last seen \(lastSeen, style: .relative) ago.")
                } else {
                    Text("Extension not running yet — follow the steps below.")
                }
            }
            .font(.callout)
            Divider()
            Text("To enable the right-click menu:")
                .font(.headline)
            VStack(alignment: .leading, spacing: 6) {
                Text("1. Click “Open System Settings” below.")
                Text("2. Go to Privacy & Security → Extensions → Finder Extensions.")
                Text("3. Turn on SeekZip, then right-click any file in Finder — the SeekZip submenu appears right away, no restart needed.")
            }
            .font(.callout)
            Button("Open System Settings") { Self.openExtensionsPane() }
                .buttonStyle(.borderedProminent)
            Text("If the menu still does not appear, quit and reopen Finder (Option-right-click the Finder icon in the Dock → Relaunch).")
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider()
            Text("Default archive app:")
                .font(.headline)
            Text(isDefaultForZip
                 ? "SeekZip opens archives when you double-click them in Finder."
                 : "Double-clicking an archive currently opens another app. Make SeekZip the default to browse archives first and extract from the right-click menu, like 7-Zip on Windows.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Make SeekZip the Default for Archives") {
                makeDefault()
            }
            .buttonStyle(.borderedProminent)
            .disabled(isDefaultForZip)
            if let defaultStatus {
                Text(defaultStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { refresh() }
    }

    private func refresh() {
        let defaults = UserDefaults(suiteName: SeekZipAppGroup.suiteName) ?? .standard
        lastSeen = defaults.object(forKey: SeekZipAppGroup.finderSyncLastSeenKey) as? Date
        isDefaultForZip = Self.isDefaultForZip
    }

    /// Ask macOS to make SeekZip the default opener for every
    /// archive type it declares. The system shows its own
    /// consent sheet; nothing changes without the user's OK.
    /// (The app registers as Alternate on purpose — it never
    /// steals the default at install time.)
    private func makeDefault() {
        Self.makeDefault { failures in
            defaultStatus = failures == 0
                ? "Done — double-click an archive to browse it in SeekZip."
                : "macOS kept the current default for \(failures) type(s)."
            refresh()
        }
    }

    /// Shared with the main-window banner: ask macOS to make
    /// SeekZip the default opener for every declared archive
    /// type. The system shows its own consent sheet.
    static func makeDefault(completion: @escaping (Int) -> Void) {
        let extensions = ["zip", "7z", "rar", "tar", "gz", "tgz",
                          "bz2", "xz", "zst", "lz4", "iso", "dmg",
                          "cab", "wim"]
        let types = extensions.compactMap { UTType(filenameExtension: $0) }
        var remaining = types.count
        var failures = 0
        for type in types {
            NSWorkspace.shared.setDefaultApplication(
                at: Bundle.main.bundleURL, toOpen: type) { error in
                DispatchQueue.main.async {
                    if error != nil { failures += 1 }
                    remaining -= 1
                    if remaining == 0 { completion(failures) }
                }
            }
        }
    }

    static var isDefaultForZip: Bool {
        NSWorkspace.shared.urlForApplication(toOpen: .zip)
            == Bundle.main.bundleURL
    }

    /// Deep link straight to the Extensions pane; falls back to
    /// opening System Settings itself when the pane URL is refused.
    private static func openExtensionsPane() {
        let pane = "x-apple.systempreferences:com.apple.ExtensionsPreferences"
        if let url = URL(string: pane), NSWorkspace.shared.open(url) { return }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:")!)
    }
}

/// General preferences: extraction behaviour.
struct GeneralSettingsView: View {
    @AppStorage("smartExtraction") private var smartExtraction = true

    var body: some View {
        Form {
            Toggle("Smart extraction", isOn: $smartExtraction)
            Text("Extract All puts a messy archive into a folder named after the archive, instead of spilling loose files into the destination. A single top-level folder extracts as-is.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .padding()
    }
}

struct SettingsView: View {
    @ObservedObject var settings: EngineSettings

    var body: some View {
        TabView {
            ScrollView {
                GeneralSettingsView()
            }
            .tabItem { Label("General", systemImage: "slider.horizontal.3") }
            // All tabs scroll, so nothing is ever clipped in
            // the fixed-size popover. The About tab keeps its
            // centered layout via minHeight: when the content
            // fits, the spacers center it; when it grows, the
            // tab scrolls instead of clipping.
            ScrollView {
                EngineSettingsView(settings: settings)
            }
            .tabItem { Label("Engines", systemImage: "gearshape") }
            ScrollView {
                FinderSettingsView()
            }
            .tabItem { Label("Finder", systemImage: "folder.badge.plus") }
            GeometryReader { geo in
                ScrollView {
                    AboutView()
                        .frame(minHeight: geo.size.height)
                }
            }
            .tabItem { Label("About", systemImage: "info.circle") }
        }
        // Fixed size, not a minimum: all tabs share it, so the
        // popover never jumps or resizes when switching tabs.
        .frame(width: 480, height: 420)
    }
}

/// The GitHub mark (Octocat) as a vector shape, drawn from the
/// Simple Icons path data (viewBox 0 0 24 24). SF Symbols has no
/// GitHub logo, so the About tab’s GitHub link uses this instead
/// of a generic link icon.
struct GitHubMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
    path.move(to: CGPoint(x: 12, y: 0.297))
    path.addCurve(to: CGPoint(x: 0, y: 12.297), control1: CGPoint(x: 5.37, y: 0.297), control2: CGPoint(x: 0, y: 5.67))
    path.addCurve(to: CGPoint(x: 8.205, y: 23.682), control1: CGPoint(x: 0, y: 17.6), control2: CGPoint(x: 3.438, y: 22.097))
    path.addCurve(to: CGPoint(x: 9.025, y: 23.105), control1: CGPoint(x: 8.805, y: 23.795), control2: CGPoint(x: 9.025, y: 23.424))
    path.addCurve(to: CGPoint(x: 9.01, y: 21.065), control1: CGPoint(x: 9.025, y: 22.82), control2: CGPoint(x: 9.015, y: 22.065))
    path.addCurve(to: CGPoint(x: 4.968, y: 19.455), control1: CGPoint(x: 5.672, y: 21.789), control2: CGPoint(x: 4.968, y: 19.455))
    path.addCurve(to: CGPoint(x: 3.633, y: 17.7), control1: CGPoint(x: 4.422, y: 18.07), control2: CGPoint(x: 3.633, y: 17.7))
    path.addCurve(to: CGPoint(x: 3.717, y: 16.971), control1: CGPoint(x: 2.546, y: 16.956), control2: CGPoint(x: 3.717, y: 16.971))
    path.addCurve(to: CGPoint(x: 5.555, y: 18.207), control1: CGPoint(x: 4.922, y: 17.055), control2: CGPoint(x: 5.555, y: 18.207))
    path.addCurve(to: CGPoint(x: 9.05, y: 19.205), control1: CGPoint(x: 6.625, y: 20.042), control2: CGPoint(x: 8.364, y: 19.512))
    path.addCurve(to: CGPoint(x: 9.81, y: 17.6), control1: CGPoint(x: 9.158, y: 18.429), control2: CGPoint(x: 9.467, y: 17.9))
    path.addCurve(to: CGPoint(x: 4.344, y: 11.67), control1: CGPoint(x: 7.145, y: 17.3), control2: CGPoint(x: 4.344, y: 16.268))
    path.addCurve(to: CGPoint(x: 5.579, y: 8.45), control1: CGPoint(x: 4.344, y: 10.36), control2: CGPoint(x: 4.809, y: 9.29))
    path.addCurve(to: CGPoint(x: 5.684, y: 5.274), control1: CGPoint(x: 5.444, y: 8.147), control2: CGPoint(x: 5.039, y: 6.927))
    path.addCurve(to: CGPoint(x: 8.984, y: 6.504), control1: CGPoint(x: 5.684, y: 5.274), control2: CGPoint(x: 6.689, y: 4.952))
    path.addCurve(to: CGPoint(x: 11.984, y: 6.099), control1: CGPoint(x: 9.944, y: 6.237), control2: CGPoint(x: 10.964, y: 6.105))
    path.addCurve(to: CGPoint(x: 14.984, y: 6.504), control1: CGPoint(x: 13.004, y: 6.105), control2: CGPoint(x: 14.024, y: 6.237))
    path.addCurve(to: CGPoint(x: 18.269, y: 5.274), control1: CGPoint(x: 17.264, y: 4.952), control2: CGPoint(x: 18.269, y: 5.274))
    path.addCurve(to: CGPoint(x: 18.389, y: 8.45), control1: CGPoint(x: 18.914, y: 6.927), control2: CGPoint(x: 18.509, y: 8.147))
    path.addCurve(to: CGPoint(x: 19.619, y: 11.67), control1: CGPoint(x: 19.154, y: 9.29), control2: CGPoint(x: 19.619, y: 10.36))
    path.addCurve(to: CGPoint(x: 14.144, y: 17.59), control1: CGPoint(x: 19.619, y: 16.28), control2: CGPoint(x: 16.814, y: 17.295))
    path.addCurve(to: CGPoint(x: 14.954, y: 19.81), control1: CGPoint(x: 14.564, y: 17.95), control2: CGPoint(x: 14.954, y: 18.686))
    path.addCurve(to: CGPoint(x: 14.939, y: 23.096), control1: CGPoint(x: 14.954, y: 21.416), control2: CGPoint(x: 14.939, y: 22.706))
    path.addCurve(to: CGPoint(x: 15.764, y: 23.666), control1: CGPoint(x: 14.939, y: 23.411), control2: CGPoint(x: 15.149, y: 23.786))
    path.addCurve(to: CGPoint(x: 24, y: 12.297), control1: CGPoint(x: 20.565, y: 22.092), control2: CGPoint(x: 24, y: 17.592))
    path.addCurve(to: CGPoint(x: 12, y: 0.297), control1: CGPoint(x: 24, y: 5.67), control2: CGPoint(x: 18.627, y: 0.297))
        // Scale the 24x24 artwork into the rect, centered.
        let scale = min(rect.width, rect.height) / 24
        let dx = rect.minX + (rect.width - 24 * scale) / 2
        let dy = rect.minY + (rect.height - 24 * scale) / 2
        return path.applying(CGAffineTransform(scaleX: scale, y: scale).concatenating(CGAffineTransform(translationX: dx, y: dy)))
    }
}
/// About: what SeekZip is, its version, and where its source lives.
/// Centered like a macOS About panel — the old left-aligned block
/// left a big empty area under the text.
struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
    }
    /// CI build number (CFBundleVersion): ci.yml sets
    /// CURRENT_PROJECT_VERSION to the GitHub run number for
    /// the build-app job, so a test can be tied to the exact
    /// build that is running. Local builds keep the project's
    /// default ("1") and hide the line.
    private var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    /// Support (donate): the QR card popover and the copy-account
    /// button. The card image (SeekZip/DonateCard.png) is bundled
    /// via the app target's Resources phase; `Image("DonateCard")`
    /// resolves it by name. `accountCopied` flips the copy button
    /// label to "Copied" for 2 seconds, same as TransPeek.
    @State private var showingDonateCard = false
    @State private var accountCopied = false

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "archivebox.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)
            Text("SeekZip")
                .font(.largeTitle)
                .fontWeight(.semibold)
            Text("Version \(version)")
                .foregroundStyle(.secondary)
            if buildNumber != "1" {
                Text("Build CI #\(buildNumber)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Browse and preview archives before extracting, extract only what you need, and create ZIP and 7z archives — free, native for Apple Silicon.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
            Link(destination: URL(string: "https://github.com/TranManhTuanLabs/SeekZip")!) {
                Label {
                    Text("SeekZip on GitHub")
                } icon: {
                    GitHubMarkShape()
                        .fill(Color.primary)
                        .frame(width: 16, height: 16)
                }
            }
            VStack(spacing: 8) {
                Text("If this app is useful to you, buy me a coffee to keep improving it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
                HStack(spacing: 12) {
                    Button("Show QR Code") { showingDonateCard = true }
                        .popover(isPresented: $showingDonateCard) {
                            VStack(spacing: 8) {
                                Image("DonateCard")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 280)
                                Text("BIDV — 2600786466 — TRAN MANH TUAN")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding()
                        }
                    Button(accountCopied ? "Copied" : "Copy Account Number") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("2600786466", forType: .string)
                        accountCopied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { accountCopied = false }
                    }
                }
            }
            Text("Free and open source. Report issues and request features on GitHub.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

/// Lock-guarded URL list for the async drop loader: the
/// `NSItemProvider` completion is @Sendable, so a captured `var`
/// would not compile cleanly under Swift 6 checking.
private final class URLCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var _urls: [URL] = []
    var urls: [URL] { lock.lock(); defer { lock.unlock() }; return _urls }
    func append(_ url: URL) { lock.lock(); _urls.append(url); lock.unlock() }
}

/// List sort order (MacPacker/Finder offer sortable columns; the
/// flat List gets a menu picker instead — same function, less chrome).
private enum EntrySortOrder: String, CaseIterable {
    case archive = "Archive order"
    case name = "Name"
    case size = "Size"
    case date = "Date"
}

/// Stream one entry's bytes to a file in `tempDir`, chunk by chunk
/// (the whole file never sits in RAM), and return the file URL.
/// On any failure the function throws and the caller never receives
/// the URL, so a partial file in the temp dir cannot be mistaken for
/// a complete one (the OS purges the temp dir).
func streamOneEntry(router: EngineRouter, archive: URL, entry: String,
                    password: String?, fileName: String,
                    in tempDir: URL) throws -> URL {
    let dest = tempDir.appendingPathComponent(fileName)
    guard FileManager.default.createFile(atPath: dest.path, contents: nil) else {
        throw EngineError.failed(exitCode: 3, message: "Cannot create temp file for \(entry)")
    }
    guard let handle = FileHandle(forWritingAtPath: dest.path) else {
        throw EngineError.failed(exitCode: 3, message: "Cannot open temp file for \(entry)")
    }
    defer { try? handle.close() }
    let ok = try router.streamEntry(archive: archive, entry: entry,
                                    password: password) { chunk in
        handle.write(chunk)
        return true
    }
    guard ok else {
        throw EngineError.failed(exitCode: 3, message: "Entry is empty: \(entry)")
    }
    return dest
}

/// Walk the nested-archive chain, streaming each level to a temp
/// file, and return the innermost archive URL (the original URL when
/// `nestedPath` is empty). Intermediate files get a unique name that
/// keeps the original extension, so an engine that sniffs by
/// extension still recognises the format — and so a level never
/// truncates the file the next level reads from (two levels can share
/// a base name).
func resolveNestedArchive(archiveURL: URL, nestedPath: [String],
                          password: String?) throws -> URL {
    guard !nestedPath.isEmpty else { return archiveURL }
    guard let router = EngineSettings.shared.makeRouter() else {
        throw EngineError.failed(exitCode: 3, message: "No engine available")
    }
    let fm = FileManager.default
    let tempDir = fm.temporaryDirectory
        .appendingPathComponent("seekzip-nested-\(UUID().uuidString)")
    try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
    var currentArchive = archiveURL
    for nestedEntry in nestedPath {
        let ext = URL(fileURLWithPath: nestedEntry).pathExtension
        let uniqueName = UUID().uuidString + (ext.isEmpty ? "" : ".\(ext)")
        currentArchive = try streamOneEntry(router: router, archive: currentArchive,
                                            entry: nestedEntry, password: password,
                                            fileName: uniqueName, in: tempDir)
    }
    return currentArchive
}

/// Stream one (file) entry to a temp file, walking the nested chain
/// first. The returned file keeps the entry's real name, so the
/// default app / Quick Look see the right extension. Temp files stay
/// in the temp dir (the OS purges them); the opened app may keep the
/// file open, so they are not deleted on quit.
func streamEntryToTempFile(archiveURL: URL, nestedPath: [String],
                           entry: ArchiveEntry, password: String?) throws -> URL {
    let resolved = try resolveNestedArchive(archiveURL: archiveURL,
                                            nestedPath: nestedPath,
                                            password: password)
    guard let router = EngineSettings.shared.makeRouter() else {
        throw EngineError.failed(exitCode: 3, message: "No engine available")
    }
    let fm = FileManager.default
    let tempDir = fm.temporaryDirectory
        .appendingPathComponent("seekzip-open-\(UUID().uuidString)")
    try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
    return try streamOneEntry(router: router, archive: resolved,
                              entry: entry.path, password: password,
                              fileName: entry.name, in: tempDir)
}

/// Extract one entry (a file, or a whole directory subtree) to a
/// fresh temp dir and return the extracted item's URL. Used by
/// drag-out: Finder asks for the file only when the drop lands, so
/// nothing is copied up front.
func extractEntryToTemp(archiveURL: URL, nestedPath: [String],
                        entry: ArchiveEntry, password: String?) throws -> URL {
    let resolved = try resolveNestedArchive(archiveURL: archiveURL,
                                            nestedPath: nestedPath,
                                            password: password)
    guard let router = EngineSettings.shared.makeRouter() else {
        throw EngineError.failed(exitCode: 3, message: "No engine available")
    }
    let fm = FileManager.default
    let tempDir = fm.temporaryDirectory
        .appendingPathComponent("seekzip-drag-\(UUID().uuidString)")
    try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
    try router.extract(archive: resolved, entries: [entry.path],
                       to: tempDir, password: password)
    return tempDir.appendingPathComponent(entry.path)
}

/// Native Quick Look (QLPreviewPanel) for one entry: the entry is
/// streamed to a temp file, then the system panel shows it (images,
/// PDFs, text — whatever the system can preview, including archives
/// via SeekZip's own Quick Look extension). Triggered from the
/// context menu, the Archive menu, and Space (Finder-style — Space
/// used to toggle the inline text preview instead). The panel is
/// shown programmatically, so the responder-chain
/// `acceptsPreviewPanelControl` dance is not needed.
final class QuickLookController: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLookController()
    private var itemURLs: [URL] = []
    /// The archive-relative paths currently shown (or being
    /// shown). Only trusted together with `isVisible`, so stale
    /// paths after the panel closes cannot block a later
    /// Quick Look.
    private var shownEntryPaths: [String] = []

    /// Show one or many entries; the panel's arrow keys move
    /// between them natively (item 5).
    func show(urls: [URL], entryPaths: [String]) {
        itemURLs = urls
        shownEntryPaths = entryPaths
        // shared() returns an optional in the current SDK — unwrap
        // it; if there is no panel (headless run), there is nothing
        // to show.
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    /// True when the panel is currently visible showing exactly
    /// these entries — used to ignore repeat triggers (e.g. a
    /// held Space key) that would otherwise re-extract the same
    /// entries over and over.
    func isShowing(entryPaths: [String]) -> Bool {
        guard let panel = QLPreviewPanel.shared(), panel.isVisible else { return false }
        return shownEntryPaths == entryPaths
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        itemURLs.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        guard itemURLs.indices.contains(index) else { return nil }
        let item: QLPreviewItem = itemURLs[index] as NSURL
        return item
    }
}

struct BrowserView: View {
    @State private var archiveURL: URL?
    @State private var info: ArchiveInfo?
    /// While a top-level listing is still streaming in, rows show
    /// unsorted — sorting tens of thousands of rows on the main
    /// thread for every snapshot would freeze the UI (see
    /// `shownEntries` and `loadTopLevelListing`).
    @State private var isLoadingList = false
    @State private var selection = Set<String>()
    @State private var status = "Open an archive to begin (⌘O)"
    @State private var filter = ""
    @State private var sortOrder = EntrySortOrder.archive
    // Background search: `shownEntries` is recomputed off the main
    // thread (debounced while typing) so filtering/sorting tens of
    // thousands of entries never freezes the UI.
    @State private var shownEntries: [ArchiveEntry] = []
    @State private var isFiltering = false
    @State private var filterTask: Task<Void, Never>?
    @State private var dropTargeted = false
    // Password prompt for encrypted archives (see `openArchive`):
    // the sheet asks once, saves to the Keychain, and retries.
    @State private var showPasswordPrompt = false
    @State private var passwordInput = ""
    @State private var passwordPromptWrong = false
    @State private var pendingPasswordURL: URL?
    // M3: where we are inside nested archives, and the Space preview.
    @State private var nestedPath: [String] = []
    // Folder browsing inside the archive (item 3): current folder
    // ("" = root) plus Back/Forward stacks. The stacks are the
    // single source of truth for where Back/Forward land.
    @State private var currentFolder = ""
    @State private var backStack: [String] = []
    @State private var forwardStack: [String] = []
    @State private var preview: EntryPreview?
    @State private var showPreview = false
    // Display-only inspector panel (polish batch, 2026-12-20).
    @State private var showInspector = false
    // Legacy ZIP filename encoding: detected codepage, plus the
    // user's manual override for this archive (nil = auto).
    @State private var detectedCodepage: Int?
    @State private var encodingOverride: Int?
    // Smart extraction: whole-archive extracts land in a folder
    // named after the archive when the top level is messy.
    @AppStorage("smartExtraction") private var smartExtraction = true
    // Recently opened archives (paths, newest first, max 10).
    @State private var recentArchives: [String] =
        UserDefaults.standard.stringArray(forKey: "recentArchives") ?? []
    // Main-window hint shown until SeekZip is the default
    // archive app or the user dismisses it for good.
    @State private var isDefaultArchiveApp =
        FinderSettingsView.isDefaultForZip
    @AppStorage("dismissedDefaultBanner")
    private var dismissedDefaultBanner = false
    @State private var lastExtractDestination: URL?
    @State private var showCommandPalette = false
    @State private var typeSelectBuffer = ""
    @State private var typeSelectDeadline = Date.distantPast
    @State private var passwordVisible = false
    // Name-conflict prompt before enqueueing an extract (item 7).
    @State private var conflictPrompt: ConflictPrompt?
    // M4: the persistent job queue (batch extract/create/test).
    // Code only — NOT compiled by SwiftPM yet: it needs full Xcode
    // for SwiftUIMacros, and the M7 Xcode project is where this file
    // first builds. Jobs run on a background Task; pause/resume/cancel
    // go through JobQueue, and the list survives app relaunch.
    @State private var queueJobs: [JobRecord] = []
    @State private var queue: JobQueue?
    // M5: rename target for the selected entry, and verify results.
    @State private var renameTo = ""
    @State private var verifySummary: String?
    // M6: engine settings (default engine + per-format overrides)
    // and the settings sheet. Listings go through the router.
    @StateObject private var engineSettings = EngineSettings.shared
    @State private var showSettings = false

    /// Recompute `shownEntries` in the background. Typing in the
    /// search field debounces (~250 ms) and cancels the previous
    /// run, so only the final query pays the filter+sort cost;
    /// listing snapshots and sort changes recompute immediately.
    private func scheduleShownEntriesUpdate(debounce: Bool) {
        filterTask?.cancel()
        let entries = info?.entries ?? []
        let query = filter
        let order = sortOrder
        let loading = isLoadingList
        let folder = currentFolder
        isFiltering = true
        filterTask = Task {
            if debounce {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if Task.isCancelled { return }
            }
            let result = await Task.detached(priority: .userInitiated) {
                Self.computeShownEntries(entries: entries, filter: query,
                                         sortOrder: order, isLoadingList: loading,
                                         folder: folder)
            }.value
            if Task.isCancelled { return }
            await MainActor.run {
                shownEntries = result
                isFiltering = false
            }
        }
    }

    /// Pure filter+sort, run off the main thread. Searching looks
    /// at the whole archive (flat results); otherwise only the
    /// current folder's direct children show. While the listing
    /// is still streaming in, rows stay in archive order; the
    /// chosen sort applies once the listing finishes.
    private static func computeShownEntries(entries: [ArchiveEntry], filter: String,
                                            sortOrder: EntrySortOrder,
                                            isLoadingList: Bool,
                                            folder: String) -> [ArchiveEntry] {
        let filtered: [ArchiveEntry]
        if filter.isEmpty {
            filtered = ArchiveBrowsing.children(of: folder, in: entries)
        } else {
            filtered = entries.filter { $0.path.localizedCaseInsensitiveContains(filter) }
        }
        if isLoadingList { return filtered }
        switch sortOrder {
        case .archive:
            return filtered
        case .name:
            return filtered.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.path.localizedStandardCompare($1.path) == .orderedAscending
            }
        case .size:
            return filtered.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.size > $1.size
            }
        case .date:
            return filtered.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                switch ($0.modified, $1.modified) {
                case (nil, nil): return $0.path < $1.path
                case (nil, _): return false
                case (_, nil): return true
                case let (a?, b?): return a > b
                }
            }
        }
    }

    // The body used to be one giant expression (VStack + List +
    // toolbar + all modifiers), and the Release compiler gave up
    // type-checking it: "unable to type-check this expression in
    // reasonable time" (SeekZipApp.swift:454). The big pieces live
    // in their own declarations now, so each is type-checked on
    // its own; `body` only assembles them.
    private var renameRow: some View {
        // Rename row: the only inline editing control left at the
        // top. Every other action lives in the native toolbar
        // (`.toolbar` on this VStack), the menu bar, or the
        // context menu, so the top of the window is one clean
        // strip instead of two rows of plain buttons.
        HStack {
            TextField("New name", text: $renameTo)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 220)
            Button("Rename") { renameSelected() }
                .disabled(selection.count != 1 || renameTo.isEmpty)
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 2)
    }

    /// Column header matching the row layout below (the safe
    /// half of the Table redesign: aligned columns without
    /// replacing List, whose selection is proven).
    private var columnHeader: some View {
        HStack(spacing: 8) {
            Text("Name")
            Spacer()
            Text("Size").frame(width: 90, alignment: .trailing)
            Text("Packed").frame(width: 90, alignment: .trailing)
            Text("Modified").frame(width: 130, alignment: .trailing)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    private var fileList: some View {
        VStack(spacing: 0) {
            columnHeader
            Divider()
            entryList
        }
    }

    private var entryList: some View {
        List(selection: $selection) {
          ForEach(Array(shownEntries.enumerated()), id: \.element.path) { index, entry in
            HStack {
                Image(systemName: entry.isDirectory ? "folder"
                    : entry.isArchive ? "archivebox" : "doc")
                if entry.isEncrypted {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(displayName(for: entry))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                // Aligned numeric columns (CRC lives in the
                // inspector now); monospaced digits keep the
                // column edges straight while scrolling.
                Text(entry.isDirectory ? "—" : ByteCountFormatter.string(
                    fromByteCount: Int64(entry.size), countStyle: .file))
                    .frame(width: 90, alignment: .trailing)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Text(entry.isDirectory || entry.packedSize == 0 ? "—"
                     : ByteCountFormatter.string(
                        fromByteCount: Int64(entry.packedSize), countStyle: .file))
                    .frame(width: 90, alignment: .trailing)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Text(entry.modified?.formatted(date: .abbreviated,
                                              time: .shortened) ?? "—")
                    .frame(width: 130, alignment: .trailing)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(index.isMultiple(of: 2)
                               ? Color.clear
                               : Color.primary.opacity(0.04))
            .tag(entry.path)
            // The whole row is the hit target, not just the
            // text: without a content shape, SwiftUI only
            // hit-tests the text and icons, so double-clicking
            // the empty space between the name (left) and the
            // CRC/size (right) did nothing. This also makes
            // drag-out work across the row.
            .contentShape(Rectangle())
            // Double-click opens: drill into a nested archive,
            // open a file in its default app (folders do nothing
            // — the list is flat, there is no folder to enter).
            // A simultaneous gesture, not an exclusive tap
            // gesture: an exclusive `.onTapGesture(count: 2)`
            // claimed the touch stream and starved the List's
            // own selection tap, so single clicks landed only
            // sometimes. With a simultaneous gesture the List
            // selects on the first tap and this fires on the
            // second — single click stays reliable.
            .simultaneousGesture(TapGesture(count: 2).onEnded { _ in openSelected(entry) })
            // No hover visual: a hover border was tried (first as
            // an overlay, then as a background shape) and kept
            // breaking single-click selection, so the owner had
            // it removed outright. Selection changes only on
            // click and arrow keys, like Finder/Keka/BetterZip,
            // and the selected row keeps the List's own highlight.
            // Drag out to Finder: the entry is promised, not
            // copied up front — Finder asks for its bytes only
            // when the drop lands (see `dragItemProvider`).
            .onDrag {
                guard let archiveURL else { return NSItemProvider() }
                return dragItemProvider(for: entry, archiveURL: archiveURL)
            } preview: {
                // Custom drag preview: the default one snapshots
                // the row in its selected state (white text)
                // without the selection background, so the name
                // came out unreadable white-on-light. An explicit
                // chip keeps the text primary-coloured on a
                // material background in both light and dark mode.
                HStack(spacing: 6) {
                    Image(systemName: entry.isDirectory ? "folder"
                        : entry.isArchive ? "archivebox" : "doc")
                    Text(displayName(for: entry))
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(.primary)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
            // Right-click menu: the same actions as the toolbar,
            // for the row under the cursor.
            .contextMenu {
                Button("Open") { selection = [entry.path]; openSelected(entry) }
                Button("Preview") { selection = [entry.path]; togglePreview() }
                Button("Quick Look") { selection = [entry.path]; quickLookSelected() }
                    .disabled(entry.isDirectory)
                Button("Extract Selected") { selection = [entry.path]; extractSelected() }
                Button("Copy Name") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(entry.name, forType: .string)
                    status = "Name copied"
                }
                Button("Copy Path") { copyEntryPath(entry) }
                if let crc = entry.crc {
                    Button("Copy CRC-32") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(crc, forType: .string)
                        status = "CRC-32 copied"
                    }
                }
                Divider()
                Button("Remove Selected", role: .destructive) { selection = [entry.path]; removeSelected() }
            }
          }
        }
        // Space opens Quick Look for the selected entry (the
        // native QLPreviewPanel, same as the context-menu
        // Quick Look) — Finder-style. The single-key form
        // takes no argument, so repeats from a held key are
        // filtered inside `quickLookSelected()` instead (it
        // ignores the trigger while the panel already shows
        // this entry). The inline text preview is still on
        // the context menu ("Preview") and follows the
        // selection while open.
        .onKeyPress(.space) {
            quickLookSelected()
            return .handled
        }
        // Return opens the selected entry (same as double-click),
        // so opening is never mouse-only (HIG).
        // Finder-style keyboard: type a name prefix to jump,
        // Cmd-Up goes to the parent folder, Cmd-Down opens.
        .onKeyPress(phases: .down) { press in
            if press.modifiers.contains(.command) {
                if press.key == .upArrow {
                    navigateBack()
                    return .handled
                }
                if press.key == .downArrow,
                   let selected = selection.first,
                   let entry = info?.entries.first(where: { $0.path == selected }) {
                    openSelected(entry)
                    return .handled
                }
                return .ignored
            }
            let typed = press.characters
            guard typed.count == 1,
                  let scalar = typed.unicodeScalars.first,
                  CharacterSet.alphanumerics.contains(scalar)
            else { return .ignored }
            if Date() > typeSelectDeadline { typeSelectBuffer = "" }
            typeSelectBuffer += typed.lowercased()
            typeSelectDeadline = Date().addingTimeInterval(1)
            if let match = shownEntries.first(where: {
                displayName(for: $0).lowercased()
                    .hasPrefix(typeSelectBuffer)
            }) {
                selection = [match.path]
            }
            return .handled
        }
        .onKeyPress(.return) {
            if let selected = selection.first,
               let entry = info?.entries.first(where: { $0.path == selected }) {
                openSelected(entry)
            }
            return .handled
        }
        // Preview follows the selection (click or arrow keys)
        // while the preview panel is open.
        // (Zero-parameter form: the one-parameter `onChange`
        // action is deprecated in macOS 14.)
        .onChange(of: selection) {
            if showPreview { loadPreview() }
        }
    }

    /// Back/Forward + clickable crumbs: archive root, nested
    /// archive chain, then folder crumbs (item 3).
    private var breadcrumbBar: some View {
        HStack(spacing: 4) {
            Button { navigateBack() } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(backStack.isEmpty && nestedPath.isEmpty)
            .help("Back")
            .accessibilityLabel("Back")
            Button { navigateForward() } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(forwardStack.isEmpty)
            .help("Forward")
            .accessibilityLabel("Forward")
            Button(archiveURL?.lastPathComponent ?? "Archive") {
                navigate(to: "")
            }
            .buttonStyle(.plain)
            .font(.footnote)
            ForEach(nestedPath, id: \.self) { nested in
                Text("›").foregroundStyle(.secondary)
                Text(nested.split(separator: "/").last.map(String.init) ?? nested)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            ForEach(ArchiveBrowsing.crumbs(for: currentFolder), id: \.self) { crumb in
                Text("›").foregroundStyle(.secondary)
                Button(crumb.split(separator: "/").last.map(String.init) ?? crumb) {
                    navigate(to: crumb)
                }
                .buttonStyle(.plain)
                .font(.footnote)
                .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    /// Shown before any archive is open: what to do next,
    /// instead of an empty list.
    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "archivebox")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Open an archive to begin")
                .font(.title3)
            Text("Drag an archive here, or choose one to browse, preview and extract its contents.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
            Button("Open Archive…") { openArchive() }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5,
                                                 dash: [6, 4]))
                .foregroundStyle(dropTargeted
                                 ? Color.accentColor : Color.secondary.opacity(0.4))
                .padding(16)
        }
    }

    /// Shown when the current folder or search has no rows.
    private var noResultsState: some View {
        VStack(spacing: 8) {
            Image(systemName: filter.isEmpty ? "folder" : "magnifyingglass")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
            Text(filter.isEmpty
                 ? "This folder is empty"
                 : "No entries match \u{201C}\(filter)\u{201D}")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    /// Display-only inspector: metadata of the single selected
    /// entry, or a hint when nothing (or several) is selected.
    private var inspectorPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let entry = inspectedEntry {
                    Image(systemName: entry.isDirectory ? "folder"
                          : entry.isArchive ? "archivebox" : "doc")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                    Text(entry.name)
                        .font(.headline)
                        .textSelection(.enabled)
                    inspectorRow("Path", entry.path)
                    inspectorRow("Kind", entry.isDirectory ? "Folder"
                                 : entry.isArchive ? "Archive" : "File")
                    if !entry.isDirectory {
                        inspectorRow("Size", ByteCountFormatter.string(
                            fromByteCount: Int64(entry.size), countStyle: .file))
                        if entry.packedSize > 0 {
                            inspectorRow("Packed", ByteCountFormatter.string(
                                fromByteCount: Int64(entry.packedSize), countStyle: .file)
                                + (entry.size > 0
                                   ? " (\(Int(Double(entry.packedSize) / Double(entry.size) * 100))%)"
                                   : ""))
                        }
                    }
                    if let modified = entry.modified {
                        inspectorRow("Modified", modified.formatted(
                            date: .abbreviated, time: .shortened))
                    }
                    if let method = entry.method {
                        inspectorRow("Method", method)
                    }
                    if let crc = entry.crc {
                        inspectorRow("CRC-32", crc)
                    }
                    inspectorRow("Encrypted", entry.isEncrypted ? "Yes" : "No")
                } else if selection.isEmpty, let info {
                    archiveCard(info)
                } else {
                    Text("\(selection.count) entries selected.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
    }

    /// Archive-level card (Bandizip-style): format, entry
    /// count, compression ratio bar, encryption, encoding.
    @ViewBuilder
    private func archiveCard(_ info: ArchiveInfo) -> some View {
        let packed = info.entries.reduce(UInt64(0)) { $0 + $1.packedSize }
        let encrypted = info.entries.filter(\.isEncrypted).count
        Image(systemName: "archivebox")
            .font(.system(size: 36))
            .foregroundStyle(.secondary)
        Text(archiveURL?.lastPathComponent ?? "Archive")
            .font(.headline)
            .textSelection(.enabled)
        inspectorRow("Format", info.format.uppercased())
        inspectorRow("Archive file", ByteCountFormatter.string(
            fromByteCount: Int64(info.physicalSize), countStyle: .file))
        inspectorRow("Entries", "\(info.entries.count)")
        inspectorRow("Size", ByteCountFormatter.string(
            fromByteCount: Int64(info.totalUncompressed), countStyle: .file))
        if packed > 0, info.totalUncompressed > 0 {
            let ratio = Double(packed) / Double(info.totalUncompressed)
            inspectorRow("Packed", ByteCountFormatter.string(
                fromByteCount: Int64(packed), countStyle: .file)
                + " (\(Int(ratio * 100))%)")
            ProgressView(value: min(ratio, 1))
                .progressViewStyle(.linear)
        }
        inspectorRow("Encrypted entries", "\(encrypted)")
        if let codepage = effectiveCodepage,
           let choice = FilenameEncoding.choice(forCodepage: codepage) {
            inspectorRow("Filename encoding", choice.name)
        }
        Button("Copy SHA-256 of Archive") { copyArchiveSHA256() }
            .controlSize(.small)
    }

    private func copyArchiveSHA256() {
        guard let archiveURL else { return }
        Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: archiveURL) else { return }
            let hex = SHA256.hex(of: data)
            await MainActor.run {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(hex, forType: .string)
                status = "SHA-256 copied"
            }
        }
    }

    private var inspectedEntry: ArchiveEntry? {
        guard selection.count == 1, let path = selection.first else { return nil }
        return info?.entries.first { $0.path == path }
    }

    private func inspectorRow(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout)
                .textSelection(.enabled)
        }
    }

    /// One-line hint: double-clicking an archive still opens
    /// another app. Dismissing hides it for good; the Settings
    /// button remains.
    private var defaultAppBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "archivebox")
                .foregroundStyle(.secondary)
            Text("Double-clicking an archive opens another app.")
                .font(.callout)
            Button("Make SeekZip the Default") {
                FinderSettingsView.makeDefault { _ in
                    isDefaultArchiveApp = FinderSettingsView.isDefaultForZip
                }
            }
            .controlSize(.small)
            Spacer()
            Button {
                dismissedDefaultBanner = true
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
            .help("Don't show again")
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.5))
    }

    /// "3 selected · 45 MB · 12 MB packed" (PeaZip-style totals).
    private var selectionSummary: String {
        let selected = (info?.entries ?? []).filter {
            selection.contains($0.path)
        }
        let size = selected.reduce(UInt64(0)) { $0 + $1.size }
        let packed = selected.reduce(UInt64(0)) { $0 + $1.packedSize }
        var summary = "\(selection.count) selected · " +
            ByteCountFormatter.string(fromByteCount: Int64(size),
                                      countStyle: .file)
        if packed > 0 {
            summary += " · " + ByteCountFormatter.string(
                fromByteCount: Int64(packed), countStyle: .file) + " packed"
        }
        return summary
    }

    /// Command palette (Atlas-style, Cmd-K): every action in
    /// one searchable list, so nothing hides in the More menu.
    private var commandPalette: some View {
        CommandPaletteView(actions: paletteActions)
    }

    private var paletteActions: [PaletteAction] {
        [
            PaletteAction(title: "Open Archive…", shortcut: "⌘O") { openArchive() },
            PaletteAction(title: "New Archive…", shortcut: "⌘⇧N") { createNewArchive() },
            PaletteAction(title: "Extract Selected", shortcut: "⌘E") { extractSelected() },
            PaletteAction(title: "Extract All", shortcut: "⌘⇧E") { extractAll() },
            PaletteAction(title: "Add Files…", shortcut: "") { addFiles() },
            PaletteAction(title: "Quick Look", shortcut: "Space") { quickLookSelected() },
            PaletteAction(title: "Verify Archive", shortcut: "") { verifyArchive() },
            PaletteAction(title: "Convert Archive…", shortcut: "") { convertArchive() },
            PaletteAction(title: "Remove Selected", shortcut: "") { removeSelected() },
            PaletteAction(title: "Show/Hide Inspector", shortcut: "⌥⌘I") { showInspector.toggle() },
            PaletteAction(title: "Settings…", shortcut: "⌘,") { showSettings = true },
        ] + recentArchives.map { path in
            PaletteAction(
                title: "Open Recent: \(URL(fileURLWithPath: path).lastPathComponent)",
                shortcut: "") { openArchive(URL(fileURLWithPath: path)) }
        }
    }

    private var statusLine: some View {
        // M6: the status line names the engine that handled the
        // archive (`ArchiveInfo.engine`, stamped by the router).
        // The spinner shows while a background filter/sort runs.
        HStack(spacing: 6) {
            if isFiltering { ProgressView().controlSize(.small) }
            Text(status + (info?.engine.map { " · engine: \($0)" } ?? ""))
                .lineLimit(1)
            if let lastExtractDestination {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(
                        [lastExtractDestination])
                }
                .buttonStyle(.link)
                .font(.footnote)
            }
            Spacer()
            if !selection.isEmpty {
                Text(selectionSummary)
            } else if !filter.isEmpty {
                Text("\(shownEntries.count) shown")
            } else if let info {
                Text("\(info.entries.count) entries")
            }
        }
        .font(.footnote).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
    }

    @ToolbarContentBuilder
    private var mainToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Menu {
                Button("Open Archive…") { openArchive() }
                if !recentArchives.isEmpty {
                    Divider()
                    ForEach(recentArchives, id: \.self) { path in
                        Button(URL(fileURLWithPath: path).lastPathComponent) {
                            openArchive(URL(fileURLWithPath: path))
                        }
                    }
                    Divider()
                    Button("Clear Recent") { clearRecents() }
                }
            } label: {
                Label("Open Archive", systemImage: "folder")
            } primaryAction: {
                openArchive()
            }
            .help("Open an archive… (menu: recent archives)")
        }
        ToolbarItem(placement: .navigation) {
            Button { createNewArchive() } label: {
                Label("New Archive", systemImage: "doc.badge.plus")
            }
            .help("Create a new archive…")
        }
        // Extract is the one primary action; the secondary
        // archive actions live in the More menu so the toolbar
        // stays uncluttered (redesign direction, 2026-11-13).
        ToolbarItem(placement: .primaryAction) {
            Button { extractSelected() } label: {
                Label("Extract", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.borderedProminent)
            .disabled(selection.isEmpty)
            .help("Extract the selected entries")
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button { addFiles() } label: {
                    Label("Add Files", systemImage: "plus.square")
                }
                .disabled(archiveURL == nil)
                Button { quickLookSelected() } label: {
                    Label("Quick Look", systemImage: "eye")
                }
                .disabled(selection.isEmpty)
                Button { verifyArchive() } label: {
                    Label("Verify", systemImage: "checkmark.shield")
                }
                .disabled(archiveURL == nil)
                Button { convertArchive() } label: {
                    Label("Convert", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(archiveURL == nil)
                Button { extractAll() } label: {
                    Label("Extract All", systemImage: "square.and.arrow.down.on.square")
                }
                .disabled(archiveURL == nil)
                Divider()
                Menu {
                    Button {
                        setEncodingOverride(nil)
                    } label: {
                        Label(autoEncodingLabel,
                              systemImage: encodingOverride == nil
                                  ? "checkmark" : "textformat")
                    }
                    Divider()
                    ForEach(FilenameEncoding.choices) { choice in
                        Button {
                            setEncodingOverride(choice.codepage)
                        } label: {
                            Label(choice.name,
                                  systemImage: encodingOverride == choice.codepage
                                      ? "checkmark" : "textformat")
                        }
                    }
                } label: {
                    Label("Filename Encoding", systemImage: "textformat")
                }
                .disabled(archiveURL == nil)
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
            .help("More archive actions")
        }
        ToolbarItem(placement: .primaryAction) {
            Button { showInspector.toggle() } label: {
                Label("Inspector", systemImage: "sidebar.right")
            }
            .help(showInspector ? "Hide Inspector" : "Show Inspector")
        }
        ToolbarItem(placement: .primaryAction) {
            Picker("Sort", selection: $sortOrder) {
                ForEach(EntrySortOrder.allCases, id: \.self) { order in
                    Text(order.rawValue).tag(order)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
        }
        ToolbarItem(placement: .primaryAction) {
            Button { showSettings = true } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .help("Settings")
            // Settings is a popover, not a sheet: a popover
            // dismisses when the user clicks outside it (or
            // presses Esc), so Settings never traps the user
            // behind a modal that only Esc can close.
            .popover(isPresented: $showSettings) {
                SettingsView(settings: engineSettings)
            }
        }
    }

    // Split into pieces: one giant body expression made the
    // Release compiler give up type-checking (CI #177).
    var body: some View {
        lifecycleLayer
    }

    // Notification receivers, split from `body`/`content`:
    // one giant modifier chain times out the type-checker
    // (CI #177, again #187).
    private var notificationLayer: some View {
        sheetLayer
        // M7: an archive opened from Finder (double-click / extension)
        // arrives via the app delegate as a notification.
        .onReceive(NotificationCenter.default.publisher(for: .seekZipOpenArchive)) { note in
            if let url = note.object as? URL { openArchive(url) }
        }
        // Menu-bar commands (see `SeekZipApp.commands`).
        .onReceive(NotificationCenter.default.publisher(for: .seekZipOpenArchiveRequest)) { _ in openArchive() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipNewArchiveRequest)) { _ in createNewArchive() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipExtractSelectedRequest)) { _ in extractSelected() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipVerifyRequest)) { _ in verifyArchive() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipConvertRequest)) { _ in convertArchive() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipAddFilesRequest)) { _ in addFiles() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipRemoveSelectedRequest)) { _ in removeSelected() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipQuickLookRequest)) { _ in quickLookSelected() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipExtractAllRequest)) { _ in extractAll() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipToggleInspectorRequest)) { _ in showInspector.toggle() }
        .onReceive(NotificationCenter.default.publisher(for: .seekZipCommandPaletteRequest)) { _ in showCommandPalette = true }
        // "Add to Archive…" from the Finder extension: the
        // extension wrote the selection to the App Group and opened
        // the app; the file is consumed here. Checked both when the
        // app becomes active and on appear (in case it was written
        // while the app was already running).
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in consumePendingCreate() }
    }

    private var lifecycleLayer: some View {
        notificationLayer
        .onAppear { consumePendingCreate() }
        // Background search triggers: typing debounces, everything
        // else (sort change, listing snapshots, listing finished)
        // recomputes immediately off the main thread.
        .onChange(of: filter) { scheduleShownEntriesUpdate(debounce: true) }
        .onChange(of: sortOrder) { scheduleShownEntriesUpdate(debounce: false) }
        .onChange(of: info?.entries.count) { scheduleShownEntriesUpdate(debounce: false) }
        .onChange(of: isLoadingList) { scheduleShownEntriesUpdate(debounce: false) }

    }

    private var content: some View {
        HStack(spacing: 0) {
            mainColumn
            if showInspector {
                Divider()
                inspectorPanel
                    .frame(width: 240)
            }
        }
        .frame(minWidth: 640, minHeight: 420)
        // The window title is the open archive's name (Finder-like);
        // the search field lives in the toolbar via `.searchable`.
        .navigationTitle(archiveURL?.lastPathComponent ?? "SeekZip")
        .searchable(text: $filter, prompt: "Filter entries")
        // Native toolbar (replaces the two hand-made button rows):
        // icon buttons with labels, grouped leading/trailing the
        // way macOS apps do it. The search field (`.searchable`)
        // and the sort picker sit in the same strip.
        .toolbar { mainToolbar }
    }

    // Sheets + drag-and-drop, split from `content` for the
    // type-checker (CI #187).
    private var sheetLayer: some View {
        content
        .sheet(item: $conflictPrompt) { prompt in
            ConflictSheetView(prompt: prompt) { resolutions in
                enqueueExtract(archiveURL: prompt.archiveURL,
                               destination: prompt.destination,
                               entries: prompt.entries,
                               resolutions: resolutions)
            }
        }
        .sheet(isPresented: $showPasswordPrompt) { passwordSheet }
        .sheet(isPresented: $showCommandPalette) { commandPalette }
        // Drag files in from Finder: an archive opens, files are
        // added to the open archive, or start a new archive.
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            handleDroppedProviders(providers)
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.accentColor, lineWidth: 2)
                    .padding(4)
            }
        }
    }

    private var mainColumn: some View {
        VStack(spacing: 0) {
            renameRow

            if let verifySummary {
                Text(verifySummary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
            }

            if let warning = info.flatMap({ EntryPathSafety.bombWarning(for: $0) }) {
                Text("⚠️ \(warning)")
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
            }

            if archiveURL == nil {
                emptyState
            } else if shownEntries.isEmpty && !isLoadingList {
                noResultsState
                breadcrumbBar
            } else {
                fileList
                breadcrumbBar
            }

            // M3: inline preview panel (Space toggles it).
            if showPreview {
                Divider()
                previewPanel
                    .frame(maxHeight: 220)
            }

            // M4: queue panel — batch jobs with pause/resume/cancel.
            if !queueJobs.isEmpty {
                Divider()
                queuePanel
            }

            Divider()
            if !isDefaultArchiveApp && !dismissedDefaultBanner {
                defaultAppBanner
            }
            statusLine
        }
    }

    private var passwordSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(width: 40, height: 40)
                    .background(.quaternary, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Password required").font(.headline)
                    Text(pendingPasswordURL?.lastPathComponent ?? "This archive")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            HStack(spacing: 6) {
                if passwordVisible {
                    TextField("Password", text: $passwordInput)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { submitPassword() }
                } else {
                    SecureField("Password", text: $passwordInput)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { submitPassword() }
                }
                Button {
                    passwordVisible.toggle()
                } label: {
                    Image(systemName: passwordVisible ? "eye.slash" : "eye")
                }
                .buttonStyle(.plain)
                .help(passwordVisible ? "Hide password" : "Show password")
                .accessibilityLabel(passwordVisible
                                    ? "Hide password" : "Show password")
            }
            if passwordPromptWrong {
                Label("Wrong password — try again.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.footnote)
            }
            Text("The password is saved in your Keychain for this archive, so previews and extracts work without asking again.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { showPasswordPrompt = false; passwordInput = "" }
                    .keyboardShortcut(.cancelAction)
                Button("Open") { submitPassword() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(passwordInput.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    /// M4: the queue panel. Jobs are persisted by `JobQueue`, so this
    /// list is the same after an app relaunch; interrupted jobs show
    /// as such and resume explicitly.
    private var queuePanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Queue").font(.headline)
                Spacer()
                Button("Refresh") { refreshQueue() }
                    .font(.caption)
            }
            // The queue scrolls inside a capped panel: with many
            // jobs it used to stretch the whole window until the
            // bottom controls fell off-screen.
            ScrollView {
                ForEach(queueJobs) { job in
                    HStack {
                        Text(job.descriptor.kind.rawValue).font(.caption)
                        Text(job.descriptor.archive).lineLimit(1).font(.caption)
                        Spacer()
                        if let fraction = job.progress {
                            ProgressView(value: fraction).frame(width: 80)
                        }
                        Text(job.status.rawValue).font(.caption)
                            .foregroundStyle(.secondary)
                        if job.status == .running || job.status == .queued {
                            Button("Pause") { queue?.pause(id: job.id); refreshQueue() }
                                .font(.caption)
                        }
                        if job.status == .paused || job.status == .interrupted {
                            Button("Resume") { queue?.resume(id: job.id); runQueueInBackground() }
                                .font(.caption)
                        }
                        if job.status == .queued || job.status == .running || job.status == .paused {
                            Button("Cancel") { queue?.cancel(id: job.id); refreshQueue() }
                                .font(.caption)
                        }
                    }
                }
            }
            .frame(maxHeight: 150)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    /// M4: lazily builds the shared queue (same store file as the CLI's
    /// `seekzip queue`, so jobs enqueued here are visible there).
    /// M6: the queue runs on the router, so queued extracts route
    /// across engines too.
    private func makeQueue() -> JobQueue? {
        if let queue { return queue }
        guard let router = engineSettings.makeRouter() else { return nil }
        let created = JobQueue(engine: router)
        queue = created
        return created
    }

    private func refreshQueue() {
        queueJobs = queue?.jobs() ?? []
    }

    /// M4: runs queued jobs on a background queue and refreshes the
    /// panel on the main queue when the runner drains the queue.
    /// (`runAll` blocks, so it must never run on the main actor.)
    private func runQueueInBackground() {
        guard let queue else { return }
        DispatchQueue.global(qos: .utility).async {
            queue.runAll()
            DispatchQueue.main.async { self.refreshQueue() }
        }
    }

    /// The preview panel: text inline, everything else as metadata
    /// with a Quick Look hint (the native QLPreviewPanel is M7).
    @ViewBuilder
    private var previewPanel: some View {
        if let preview {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(preview.entryPath).font(.headline).lineLimit(1)
                    Spacer()
                    Text(preview.kind.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Close") { showPreview = false }
                }
                if let text = preview.text {
                    ScrollView {
                        Text(text)
                            .font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if preview.truncated {
                        Text("Showing the first \(preview.linesShown) lines — extract the file to see the rest.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if let note = preview.note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(8)
        } else {
            Text("Select an entry and press Space to preview it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(8)
        }
    }

    /// M3: open the selected entry's preview with the core provider.
    /// Text streams in (max 64 KB / 200 lines); images, PDFs and
    /// binary entries report back as "use Quick Look".
    /// M7: the preview goes through the router, so an XAD-only
    /// archive previews via a temporary extraction (core fallback)
    /// instead of failing on the missing 7zz stream.
    /// Toggles the inline panel: pressing it again while the panel
    /// is open closes the panel (it used to re-open it every time
    /// — the `showPreview = true` below never turned it off).
    /// Reached from the context menu ("Preview"); Space now opens
    /// Quick Look instead.
    private func togglePreview() {
        if showPreview {
            showPreview = false
            preview = nil
            return
        }
        guard let archiveURL,
              let selected = selection.first,
              let entry = info?.entries.first(where: { $0.path == selected }) else { return }
        showPreview = true
        loadPreview(archiveURL: archiveURL, entry: entry)
    }

    /// Load (or reload) the preview for the current selection, without
    /// toggling the panel — used when the selection moves while the
    /// panel is already open (click, arrow keys).
    private func loadPreview() {
        guard let archiveURL,
              let selected = selection.first,
              let entry = info?.entries.first(where: { $0.path == selected }) else { return }
        loadPreview(archiveURL: archiveURL, entry: entry)
    }

    private func loadPreview(archiveURL: URL, entry: ArchiveEntry) {
        Task {
            do {
                guard let router = engineSettings.makeRouter() else {
                    status = "No engine available"
                    return
                }
                let provider = PreviewProvider(engine: router)
                let loaded = nestedPath.isEmpty
                    ? try provider.preview(archive: archiveURL, entry: entry)
                    : try provider.previewNested(archive: archiveURL,
                                                 nestedPath: nestedPath,
                                                 entry: entry)
                preview = loaded
            } catch {
                status = "Preview failed: \(error)"
            }
        }
    }

    /// Copy the entry's path inside the archive to the clipboard.
    private func copyEntryPath(_ entry: ArchiveEntry) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(entry.path, forType: .string)
    }

    /// M3: drill into a nested archive entry, in place.
    /// M6: listings go through the router (XAD fallback applies
    /// inside nested archives too).
    private func drillInto(_ entry: ArchiveEntry) {
        guard entry.isArchive, let archiveURL else { return }
        let next = nestedPath + [entry.path]
        Task {
            do {
                guard let router = engineSettings.makeRouter() else {
                    status = "No engine available"
                    return
                }
                let loaded = try router.listNested(archive: archiveURL,
                                                   nestedPath: next)
                nestedPath = next
                info = loaded
                preview = nil
                showPreview = false
                resetFolderNavigation()
                status = "\(loaded.entries.count) entries inside \(entry.path)"
            } catch {
                status = "Cannot open nested archive: \(error)"
            }
        }
    }

    /// M3: one level back up out of a nested archive. Back at the
    /// root, the listing streams in progressively like a fresh open.
    private func goBack() {
        guard let archiveURL else { return }
        let next = Array(nestedPath.dropLast())
        if next.isEmpty {
            nestedPath = []
            preview = nil
            showPreview = false
            resetFolderNavigation()
            loadTopLevelListing(url: archiveURL)
            return
        }
        Task {
            do {
                guard let router = engineSettings.makeRouter() else {
                    status = "No engine available"
                    return
                }
                let loaded = try router.listNested(archive: archiveURL, nestedPath: next)
                nestedPath = next
                info = loaded
                preview = nil
                showPreview = false
                resetFolderNavigation()
                status = "\(loaded.entries.count) entries"
            } catch {
                status = "Cannot go back: \(error)"
            }
        }
    }

    private func openArchive() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openArchive(url)
    }

    /// M7: open an archive URL directly (Finder double-click /
    /// extension), without the file panel. A header-encrypted archive
    /// (or a wrong stored password) throws `wrongPassword` — the
    /// router deliberately does not fall back to XAD for that error,
    /// so it reaches here and the password sheet asks the user
    /// instead of failing with a bare status line.
    private func openArchive(_ url: URL, password: String? = nil) {
        archiveURL = url
        recordRecent(url)
        // A manual encoding choice belongs to one archive; a new
        // archive starts from auto-detection again.
        if password == nil { encodingOverride = nil }
        detectedCodepage = FilenameEncoding.detectCodepage(archive: url)
        nestedPath = []
        preview = nil
        showPreview = false
        resetFolderNavigation()
        loadTopLevelListing(url: url, password: password)
    }

    /// Load a top-level listing progressively: rows appear as 7zz
    /// streams them in (a snapshot every 500 entries) instead of
    /// waiting for the whole listing — a 50k-entry archive used to
    /// show nothing for ~11 s. The parse runs in a detached task
    /// (off the main actor), so the UI stays responsive while it
    /// streams; snapshots go back through the main queue. Sorting
    /// stays off while loading (see `shownEntries`) and applies once
    /// to the finished list. A header-encrypted archive (or a wrong
    /// stored password) throws `wrongPassword` and the password
    /// sheet asks the user, same as before.
    private func loadTopLevelListing(url: URL, password: String? = nil) {
        guard let router = engineSettings.makeRouter() else {
            status = "No engine available"
            return
        }
        router.filenameCodepage = effectiveCodepage
        isLoadingList = true
        status = "Loading…"
        let physicalSize: UInt64
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? NSNumber {
            physicalSize = size.uint64Value
        } else {
            physicalSize = 0
        }
        Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) {
                    var collected: [ArchiveEntry] = []
                    return try router.listStreaming(archive: url, password: password) { entry in
                        collected.append(entry)
                        if collected.count % 500 == 0 {
                            let snapshot = collected
                            DispatchQueue.main.async {
                                self.info = ArchiveInfo(
                                    path: url.path,
                                    format: url.pathExtension.lowercased(),
                                    physicalSize: physicalSize,
                                    entries: snapshot)
                                self.status = "Loading… \(snapshot.count) entries"
                            }
                        }
                        return true
                    }
                }.value
                info = loaded
                isLoadingList = false
                status = "\(loaded.entries.count) entries · " +
                         ByteCountFormatter.string(fromByteCount: Int64(loaded.totalUncompressed),
                                                   countStyle: .file) + " uncompressed"
            } catch EngineError.wrongPassword {
                isLoadingList = false
                pendingPasswordURL = url
                passwordPromptWrong = password != nil
                passwordInput = ""
                showPasswordPrompt = true
                status = "This archive needs a password"
            } catch {
                isLoadingList = false
                status = "Error: \(error)"
            }
        }
    }

    /// The password sheet's Open button: save to the Keychain (so
    /// previews, extracts and reloads resolve it too) and retry the
    /// listing with the password. A wrong password re-opens the sheet
    /// with the error flag (see `openArchive`'s catch).
    private func submitPassword() {
        guard let url = pendingPasswordURL, !passwordInput.isEmpty else { return }
        let password = passwordInput
        passwordInput = ""
        showPasswordPrompt = false
        try? PasswordStore.shared.save(password: password, for: url.path)
        openArchive(url, password: password)
    }

    /// Picks up an "Add to Archive…" handoff from the Finder
    /// extension: the extension wrote the selected paths to
    /// `pending-create.json` in the App Group container and opened
    /// the app; the file is read and deleted here, and the New
    /// Archive dialog opens with those sources.
    private func consumePendingCreate() {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: SeekZipAppGroup.suiteName) else { return }
        let file = container.appendingPathComponent(SeekZipAppGroup.pendingCreateFileName)
        guard let data = try? Data(contentsOf: file),
              let paths = try? JSONDecoder().decode([String].self, from: data),
              !paths.isEmpty else { return }
        try? FileManager.default.removeItem(at: file)
        createNewArchive(sources: paths.map { URL(fileURLWithPath: $0) })
    }

    /// Create a new archive from files (menu ⌘⇧N, or files dropped
    /// onto the window with no archive open). Picks the source files
    /// first, then the destination; the format follows the destination
    /// extension (7z / ZIP / TAR, default 7z). The new archive opens
    /// in the browser when it is created.
    private func createNewArchive(sources: [URL]? = nil) {
        let picked: [URL]
        if let sources {
            picked = sources
        } else {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = true
            panel.prompt = "Choose"
            guard panel.runModal() == .OK else { return }
            picked = panel.urls
        }
        guard !picked.isEmpty else { return }
        let save = NSSavePanel()
        save.nameFieldStringValue = "Archive.7z"
        save.prompt = "Create"
        // Compression preset (Fast / Normal / Maximum / Ultra),
        // default Normal. The old default was Ultra (level 9), which
        // costs ~3x the time of level 7 for ~1% smaller output
        // (parity research: mx=9 took 163 s on 150 MB of text).
        let presetPopup = NSPopUpButton()
        presetPopup.addItems(withTitles: CompressionPreset.allCases.map(\.label))
        presetPopup.selectItem(at: CompressionPreset.allCases.firstIndex(of: .normal) ?? 1)
        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 28))
        let accessoryLabel = NSTextField(labelWithString: "Compression:")
        accessoryLabel.frame = NSRect(x: 0, y: 4, width: 90, height: 20)
        presetPopup.frame = NSRect(x: 95, y: 0, width: 200, height: 26)
        accessory.addSubview(accessoryLabel)
        accessory.addSubview(presetPopup)
        save.accessoryView = accessory
        guard save.runModal() == .OK, let dest = save.url else { return }
        let ext = dest.pathExtension.lowercased()
        let format = (ext == "zip" || ext == "7z" || ext == "tar") ? ext : "7z"
        let finalDest = (ext == "zip" || ext == "7z" || ext == "tar")
            ? dest : dest.appendingPathExtension("7z")
        let selectedPreset = presetPopup.indexOfSelectedItem
        let preset = (0..<CompressionPreset.allCases.count).contains(selectedPreset)
            ? CompressionPreset.allCases[selectedPreset] : .normal
        Task {
            do {
                let engine = try SevenZipEngine()
                try engine.create(archive: finalDest, sources: picked,
                                  format: format, level: preset.level)
                status = "Created \(finalDest.lastPathComponent)"
                openArchive(finalDest)
            } catch {
                status = "Create failed: \(error)"
            }
        }
    }

    /// Open the selected entry: drill into a nested archive, open a
    /// file in its default app, do nothing for folders (the list is
    /// flat — there is no folder to navigate into). This is what
    /// double-click, Return and the context menu's Open all call, so
    /// no action is mouse-only (HIG).
    private func openSelected(_ entry: ArchiveEntry) {
        if entry.isDirectory { navigate(to: entry.path); return }
        if entry.isArchive { drillInto(entry); return }
        openEntryInDefaultApp(entry)
    }

    // MARK: - Folder navigation (item 3)

    /// Enter a folder (or jump to a breadcrumb crumb), pushing
    /// the current folder onto the Back stack.
    private func navigate(to folder: String) {
        guard folder != currentFolder else { return }
        backStack.append(currentFolder)
        forwardStack = []
        currentFolder = folder
        selection = []
        scheduleShownEntriesUpdate(debounce: false)
    }

    /// Back: folder history first, then out of a nested archive.
    private func navigateBack() {
        if let previous = backStack.popLast() {
            forwardStack.append(currentFolder)
            currentFolder = previous
            selection = []
            scheduleShownEntriesUpdate(debounce: false)
        } else if !nestedPath.isEmpty {
            goBack()
        }
    }

    private func navigateForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(currentFolder)
        currentFolder = next
        selection = []
        scheduleShownEntriesUpdate(debounce: false)
    }

    /// A new archive (or nested level) starts at its root with
    /// empty history.
    private func resetFolderNavigation() {
        currentFolder = ""
        backStack = []
        forwardStack = []
    }

    /// Row label: bare name while browsing a folder, full path
    /// while searching the whole archive.
    private func displayName(for entry: ArchiveEntry) -> String {
        if filter.isEmpty {
            return entry.path.split(separator: "/").last.map(String.init) ?? entry.path
        }
        return entry.path
    }

    /// Open one entry in its default app: stream its bytes to a temp
    /// file and hand it to the workspace. The streaming runs in a
    /// detached task (off the main actor) and writes chunk by chunk
    /// to disk, so a huge file neither freezes the UI nor sits whole
    /// in RAM — the old version accumulated a `Data` on the main
    /// actor. Also fixed here: the old version streamed with
    /// `password: nil`, so entries from a password-protected archive
    /// could never open; the stored password is used now.
    private func openEntryInDefaultApp(_ entry: ArchiveEntry) {
        guard let archiveURL else { return }
        let nested = nestedPath
        let password = PasswordStore.shared.password(for: archiveURL.path)
        Task {
            do {
                let dest = try await Task.detached(priority: .userInitiated) {
                    try streamEntryToTempFile(archiveURL: archiveURL,
                                              nestedPath: nested,
                                              entry: entry, password: password)
                }.value
                _ = NSWorkspace.shared.open(dest)
                status = "Opened \(entry.path)"
            } catch {
                status = "Cannot open \(entry.path): \(error)"
            }
        }
    }
    /// Quick Look the selected entries in the system panel
    /// (images, PDFs, text, archives — whatever the system can
    /// preview). Files only: a directory has no single file to
    /// show. Several selected files show together and the panel's
    /// arrow keys move between them (item 5). Entries stream to
    /// temp files first (see `openEntryInDefaultApp` for why the
    /// streaming is detached and chunked).
    private func quickLookSelected() {
        guard let archiveURL else { return }
        // Selected files in list order, capped: every previewed
        // file is extracted to a temp file, so an unbounded
        // selection could mean gigabytes of temp data.
        let cap = 50
        let selected = shownEntries.filter {
            selection.contains($0.path) && !$0.isDirectory
        }
        let entries = Array(selected.prefix(cap))
        guard !entries.isEmpty else { return }
        // A held Space key repeats the event: ignore it while the
        // panel is already showing these entries, so they are not
        // re-extracted over and over. (The KeyPress value that
        // would let us filter repeats is not available from
        // `onKeyPress` in this SDK — the single-key form takes
        // no argument and there is no Set form.)
        if QuickLookController.shared.isShowing(entryPaths: entries.map(\.path)) { return }
        if selected.count > cap {
            status = "Quick Look shows the first \(cap) of \(selected.count) selected files"
        }
        let nested = nestedPath
        let password = PasswordStore.shared.password(for: archiveURL.path)
        Task {
            do {
                let urls = try await Task.detached(priority: .userInitiated) {
                    try entries.map { entry in
                        try streamEntryToTempFile(archiveURL: archiveURL,
                                                  nestedPath: nested,
                                                  entry: entry, password: password)
                    }
                }.value
                QuickLookController.shared.show(urls: urls,
                                                entryPaths: entries.map(\.path))
            } catch {
                status = "Quick Look failed: \(error)"
            }
        }
    }

    /// Build the drag-out item for one row: a file representation
    /// that Finder loads on demand (when the drop lands). The entry
    /// is extracted to a temp file only then — nothing is copied up
    /// front, and a huge file does not block the drag from starting.
    /// `registerFileRepresentation` is the way to promise a file
    /// from SwiftUI: `NSFilePromiseProvider` does NOT conform to
    /// `NSItemProviderWriting`, so it cannot be wrapped in an
    /// `NSItemProvider` (that was the batch-2 build error).
    private func dragItemProvider(for entry: ArchiveEntry, archiveURL: URL) -> NSItemProvider {
        let fileType: String
        if entry.isDirectory {
            fileType = "public.folder"
        } else {
            fileType = UTType(filenameExtension: URL(fileURLWithPath: entry.name).pathExtension)?.identifier
                ?? "public.data"
        }
        let password = PasswordStore.shared.password(for: archiveURL.path)
        let nested = nestedPath
        let provider = NSItemProvider()
        provider.suggestedName = entry.name
        provider.registerFileRepresentation(forTypeIdentifier: fileType, visibility: .all) { completion in
            do {
                let url = try extractEntryToTemp(archiveURL: archiveURL,
                                                 nestedPath: nested,
                                                 entry: entry, password: password)
                completion(url, true, nil)
            } catch {
                completion(nil, false, error)
            }
            return nil
        }
        return provider
    }

    /// Drag & drop in (Finder → SeekZip): resolve the dropped file
    /// URLs, then hand them to `handleDroppedURLs` on the main queue.
    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !fileProviders.isEmpty else { return false }
        let group = DispatchGroup()
        let collector = URLCollector()
        for provider in fileProviders {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { collector.append(url) }
                group.leave()
            }
        }
        group.notify(queue: .main) { self.handleDroppedURLs(collector.urls) }
        return true
    }

    /// What a drop means depends on what was dropped and what is
    /// open: one archive opens it; files dropped onto an open archive
    /// are added to it; files dropped with nothing open start a new
    /// archive (the MacPacker/Keka pattern).
    private func handleDroppedURLs(_ urls: [URL]) {
        guard !urls.isEmpty else {
            status = "Couldn't read the dropped files"
            return
        }
        if urls.count == 1, SevenZipEngine.format(of: urls[0]) != nil {
            openArchive(urls[0])
            return
        }
        if archiveURL != nil {
            addFiles(sources: urls)
            return
        }
        createNewArchive(sources: urls)
    }

    /// M5: reload the current archive's listing after an edit, so the
    /// list, CRC column and counts reflect the new contents.
    private func reloadListing() {
        guard let archiveURL else { return }
        if nestedPath.isEmpty {
            loadTopLevelListing(url: archiveURL)
            return
        }
        Task {
            do {
                guard let router = engineSettings.makeRouter() else {
                    status = "No engine available"
                    return
                }
                let loaded = try router.listNested(archive: archiveURL,
                                                   nestedPath: nestedPath)
                info = loaded
                status = "\(loaded.entries.count) entries"
            } catch {
                status = "Error: \(error)"
            }
        }
    }

    /// M5: add files to the archive (temp-copy + atomic replace in
    /// the core, so a failed add leaves the original untouched).
    /// With `sources` given (drag & drop), the panel is skipped.
    private func addFiles(sources: [URL]? = nil) {
        guard let archiveURL else { return }
        let picked: [URL]
        if let sources {
            picked = sources
        } else {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = true
            panel.prompt = "Add"
            guard panel.runModal() == .OK else { return }
            picked = panel.urls
        }
        guard !picked.isEmpty else { return }
        Task {
            do {
                let engine = try SevenZipEngine()
                try engine.addEntries(archive: archiveURL,
                                      sources: picked)
                status = "Added \(picked.count) file(s)"
                reloadListing()
            } catch {
                status = "Add failed: \(error)"
            }
        }
    }

    /// M5: remove the selected entries (temp-copy + atomic replace).
    private func removeSelected() {
        guard let archiveURL else { return }
        let names = Array(selection)
        Task {
            do {
                let engine = try SevenZipEngine()
                try engine.removeEntries(archive: archiveURL, entries: names)
                selection.removeAll()
                status = "Removed \(names.count) entr\(names.count == 1 ? "y" : "ies")"
                reloadListing()
            } catch {
                status = "Remove failed: \(error)"
            }
        }
    }

    /// M5: rename the single selected entry to `renameTo`.
    private func renameSelected() {
        guard let archiveURL, let old = selection.first,
              !renameTo.isEmpty else { return }
        let newName = renameTo
        Task {
            do {
                let engine = try SevenZipEngine()
                try engine.renameEntries(archive: archiveURL,
                                         renames: [(old: old, new: newName)])
                renameTo = ""
                selection.removeAll()
                status = "Renamed to \(newName)"
                reloadListing()
            } catch {
                status = "Rename failed: \(error)"
            }
        }
    }

    /// M5: convert the archive to 7z (ZIP/7z/TAR targets are offered
    /// by the core; RAR is impossible and the core says so).
    /// M6: conversion goes through the router, so a legacy archive
    /// (e.g. StuffIt, via XAD) can be the source.
    private func convertArchive() {
        guard let archiveURL else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = archiveURL.deletingPathExtension()
            .appendingPathExtension("7z").lastPathComponent
        panel.prompt = "Convert"
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        Task {
            do {
                guard let router = engineSettings.makeRouter() else {
                    status = "No engine available"
                    return
                }
                try router.convert(archive: archiveURL, to: dest)
                status = "Converted to \(dest.lastPathComponent)"
            } catch {
                status = "Convert failed: \(error)"
            }
        }
    }

    /// M5: per-entry CRC verification (COR-02). Bad entries are
    /// listed in the summary instead of stopping at the first one.
    private func verifyArchive() {
        guard let archiveURL else { return }
        verifySummary = "Verifying…"
        Task {
            do {
                let engine = try SevenZipEngine()
                let results = try engine.verify(archive: archiveURL)
                let bad = results.filter {
                    $0.status == .mismatch || $0.status == .error
                }
                verifySummary = bad.isEmpty
                    ? "Verified: \(results.count) entries OK"
                    : "Verified: \(results.count - bad.count)/\(results.count) OK — bad: \(bad.map(\.entryPath).joined(separator: ", "))"
            } catch {
                verifySummary = "Verify failed: \(error)"
            }
        }
    }

    /// M4: Extract Selected now enqueues a job instead of extracting
    /// inline — the queue runs it in the background, shows progress in
    /// the queue panel, and survives an app relaunch.
    private func extractSelected() {
        guard let archiveURL, makeQueue() != nil else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Extract Here"
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        let entries = Array(selection)
        // Ask before overwriting: scan the destination for name
        // conflicts and let the user decide per file (item 7).
        // No conflicts -> enqueue straight away, as before.
        let conflicts = ExtractConflicts.scan(
            entries: info?.entries ?? [], selected: entries, destination: dest)
        if conflicts.isEmpty {
            enqueueExtract(archiveURL: archiveURL, destination: dest,
                           entries: entries, resolutions: [:])
        } else {
            conflictPrompt = ConflictPrompt(
                archiveURL: archiveURL, destination: dest, entries: entries,
                conflicts: conflicts,
                resolutions: Dictionary(uniqueKeysWithValues:
                    conflicts.map { ($0, ConflictResolution.keepBoth) }))
        }
    }

    /// Enqueue the extract job with the user's conflict decisions
    /// stored on it, so they survive an app relaunch with the job.
    private func enqueueExtract(archiveURL: URL, destination: URL,
                                entries: [String]?,
                                resolutions: [String: ConflictResolution]) {
        guard let queue = makeQueue() else { return }
        queue.enqueue(JobDescriptor(
            kind: .extract, archive: archiveURL.path,
            destination: destination.path, entries: entries,
            conflictResolutions: resolutions.mapValues(\.rawValue),
            filenameCodepage: effectiveCodepage))
        refreshQueue()
        lastExtractDestination = destination
        status = entries.map {
            "Queued extraction of \($0.count) entries to \(destination.path)"
        } ?? "Queued extraction to \(destination.path)"
        runQueueInBackground()
    }

    /// The codepage in force: manual override wins over detection.
    private var effectiveCodepage: Int? {
        encodingOverride ?? detectedCodepage
    }

    private var autoEncodingLabel: String {
        if let detectedCodepage,
           let choice = FilenameEncoding.choice(forCodepage: detectedCodepage) {
            return "Auto (detected: \(choice.name))"
        }
        return "Auto"
    }

    /// Apply a manual encoding choice (nil = back to auto) and
    /// relist so names update immediately.
    private func setEncodingOverride(_ codepage: Int?) {
        encodingOverride = codepage
        if let archiveURL {
            loadTopLevelListing(url: archiveURL)
        }
    }

    /// Extract the whole archive, smart-foldered when enabled:
    /// a messy top level lands in a folder named after the
    /// archive instead of spilling into the destination.
    private func extractAll() {
        guard let archiveURL, makeQueue() != nil else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Extract Here"
        guard panel.runModal() == .OK, var dest = panel.url else { return }
        if smartExtraction,
           let folder = SmartExtraction.targetFolder(
               archive: archiveURL, entries: info?.entries ?? [],
               destination: dest) {
            dest = folder
        }
        let conflicts = ExtractConflicts.scan(
            entries: info?.entries ?? [], selected: nil, destination: dest)
        if conflicts.isEmpty {
            enqueueExtract(archiveURL: archiveURL, destination: dest,
                           entries: nil, resolutions: [:])
        } else {
            conflictPrompt = ConflictPrompt(
                archiveURL: archiveURL, destination: dest, entries: nil,
                conflicts: conflicts,
                resolutions: Dictionary(uniqueKeysWithValues:
                    conflicts.map { ($0, ConflictResolution.keepBoth) }))
        }
    }

    /// Remember an opened archive for the Open menu (max 10).
    private func recordRecent(_ url: URL) {
        var recents = recentArchives.filter { $0 != url.path }
        recents.insert(url.path, at: 0)
        recentArchives = Array(recents.prefix(10))
        UserDefaults.standard.set(recentArchives, forKey: "recentArchives")
    }

    private func clearRecents() {
        recentArchives = []
        UserDefaults.standard.removeObject(forKey: "recentArchives")
    }
}

/// One command-palette row: title, shortcut hint, action.
struct PaletteAction: Identifiable {
    let id = UUID()
    let title: String
    let shortcut: String
    let run: () -> Void
}

/// Searchable action list; Enter runs the first match.
struct CommandPaletteView: View {
    let actions: [PaletteAction]
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var matches: [PaletteAction] {
        query.isEmpty ? actions : actions.filter {
            $0.title.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Type a command…", text: $query)
                .textFieldStyle(.plain)
                .font(.title3)
                .padding(12)
                .onSubmit {
                    if let first = matches.first {
                        dismiss()
                        first.run()
                    }
                }
            Divider()
            List(matches) { action in
                Button {
                    dismiss()
                    action.run()
                } label: {
                    HStack {
                        Text(action.title)
                        Spacer()
                        Text(action.shortcut)
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
        }
        .frame(width: 440, height: 360)
    }
}

/// One pending extract waiting on name-conflict decisions.
struct ConflictPrompt: Identifiable {
    let id = UUID()
    var archiveURL: URL
    var destination: URL
    /// nil = whole archive (Extract All).
    var entries: [String]?
    var conflicts: [String]
    var resolutions: [String: ConflictResolution]
}

/// Sheet asking Keep Both / Replace / Skip per conflicting file,
/// with apply-to-all shortcuts. Default is Keep Both — the only
/// choice that cannot lose data.
struct ConflictSheetView: View {
    let prompt: ConflictPrompt
    let onConfirm: ([String: ConflictResolution]) -> Void
    @State private var resolutions: [String: ConflictResolution]
    @Environment(\.dismiss) private var dismiss

    init(prompt: ConflictPrompt,
         onConfirm: @escaping ([String: ConflictResolution]) -> Void) {
        self.prompt = prompt
        self.onConfirm = onConfirm
        _resolutions = State(initialValue: prompt.resolutions)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(prompt.conflicts.count) file(s) already exist")
                .font(.headline)
            Text("Extracting to \(prompt.destination.path) would overwrite these files. Choose what to do with each one.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text("Apply to all:")
                    .font(.subheadline)
                Button("Keep Both") { applyToAll(.keepBoth) }
                Button("Replace") { applyToAll(.replace) }
                Button("Skip") { applyToAll(.skip) }
            }
            List(prompt.conflicts, id: \.self) { path in
                HStack {
                    Text(path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Picker("", selection: binding(for: path)) {
                        Text("Keep Both").tag(ConflictResolution.keepBoth)
                        Text("Replace").tag(ConflictResolution.replace)
                        Text("Skip").tag(ConflictResolution.skip)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 260)
                }
            }
            .frame(minHeight: 160, maxHeight: 320)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Extract") {
                    onConfirm(resolutions)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 560)
    }

    private func binding(for path: String) -> Binding<ConflictResolution> {
        Binding(get: { resolutions[path] ?? .keepBoth },
                set: { resolutions[path] = $0 })
    }

    private func applyToAll(_ resolution: ConflictResolution) {
        for path in prompt.conflicts { resolutions[path] = resolution }
    }
}
