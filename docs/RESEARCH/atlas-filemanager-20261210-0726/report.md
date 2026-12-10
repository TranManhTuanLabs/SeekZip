# Atlas File Manager — Research Report

> **Status:** Draft, local only. Not synced to any repo.
> **Date:** 2026-12-10. **Sources:** https://github.com/neondeex/atlas-filemanager (main, commit `7f99acd`, read 2026-12-10) and https://atlasnative.com/ (home, /benchmarks, /download, Terms of Service via search).
> **How to read this:** every claim is marked **verified** (read in the repo/site) or **inferred** (reasonable conclusion, not directly observed). The website's exact CSS/hover implementation could **not** be verified — the site source is not public and a text fetch cannot show styling (see §3.4).

## 1. What Atlas is — verified facts

| | |
|---|---|
| **What** | A native, GPU-accelerated, local-first file manager for Windows (10/11) and Linux. macOS is planned, not built. |
| **Tagline** | "The file manager at the speed of thought." |
| **Tech stack** | Rust + GPUI (Zed's GPU UI framework; Atlas vendors patched forks of GPUI and `gpui-component` under `vendor/`, Apache-2.0). Native OS primitives: `NtQueryDirectoryFile` enumeration, `CopyFile2`, atomic NTFS metadata ops. |
| **License** | **GNU AGPL-3.0-or-later** — the same license as TransPeek mac. The Atlas name and logo are explicitly NOT covered by the AGPL (README, License section). Third-party components keep their own licenses (`legal/THIRD-PARTY-NOTICES.txt`, 2.6 MB). |
| **Age / traction** | Repo created 2026-11-04 — about 5 weeks old at research time. 240 commits, 662 stars, 43 forks, 7 releases. Current version **0.1.10** (2026-12-05) — still alpha, fix-focused changelog, frequent releases. |
| **Distribution** | Free on the Microsoft Store (MSIX, auto-updating); Linux via signed APT/DNF/Pacman/Zypper repos, AUR, AppImage, Nix flake. No account required. |
| **Architecture** | Workspace crates: `atlas-model` (state/settings), `atlas-core` (FS, search, preview, conversion, archives, cloud), `atlas-ui` (GPUI views/overlays/themes), `atlas-win-space` (disk analyzer), `atlas-search-service` (background indexed search), `extensions/` (first-party declarative + sidecar extensions). See `ARCHITECTURE.md`. |
| **Performance claim** | Published medians on Windows 11 (Ryzen 7 5800X, RTX 3070, NVMe): 100,000-file folder opens in 48 ms vs Explorer 5,000 ms+ (**100×**); warm window 53 ms to first render; cold launch 155 ms; copy 2,000 small files 356 ms vs 1,979 ms. Full methodology + hardware on atlasnative.com/benchmarks. |

## 2. The Pro + open-source model — how it actually works

This is the part most worth copying. The whole mechanism is in the public repo — there is no hidden server and no secret in the app.

### 2.1 Free vs Pro (verified)

| Capability | Free | Full / Premium |
|---|---|---|
| Saved cloud / SFTP / FTP connections | 1 | No limit |
| Profiles | 2 (creation/duplication blocked at the cap) | No limit |
| Side-by-side panes (tab containers, not tabs) | 2 (further splits blocked) | No limit |
| Batch rename | Up to 25 files per operation | No limit |
| Conversion | 1 source file per operation, 10 converted files per local calendar day | Batch conversion, no daily limit |
| Everything else (tabs, views, search, file ops, previews, themes, vaults, Drop Zone) | Unchanged | Unchanged |

Pricing (verified on atlasnative.com): **Free forever, no account.** **Founding License $13.99 one-time, lifetime, up to 5 Windows PCs**, includes the final 1.0 license. A second tier, **Lifetime Pro (up to 10 PCs, includes future major upgrades and Pro features)**, is described in the Terms of Service (2026-11-05) and on /download — **its price was not shown on any page fetched; unverified**. Premium is also sold as a Microsoft Store add-on, billed by Microsoft. Copy line on /download: "Start free, upgrade once if you want more. No subscription."

### 2.2 How Pro is gated in an open-source repo (verified in code)

The design has three layers, all public:

**Layer 1 — compile-time baseline.** Edition restrictions are opt-in at build time via a Cargo feature flag (`docs/build-editions.md`):
- `cargo build --release` = **Full** edition (no limits).
- `cargo build --release --features free` = **Free** edition (the 5 limits above).
- The same `free` feature is forwarded through `atlas-ui`, `atlas-core`, and `atlas-model`. "There is no settings-file or environment-variable override."

The core is ~40 lines in `crates/atlas-model/src/edition.rs` (verified): an `Edition` enum (`Free`/`Full`), a `BUILD` const selected by `cfg!(feature = "free")`, a runtime `ENTITLED` atomic bool, `current()` returning Full once entitled, and a `check(feature, count)` that rejects the whole action before any state changes (never truncates an operation to fit a limit).

**Layer 2 — runtime entitlement.** A verified entitlement raises a Free build to Full while it runs (`atlas_model::edition::current()`); "nothing else can, and the baseline never changes." Two sources, checked at startup and on activation (`crates/atlas-core/src/license/mod.rs`, verified):
- **Microsoft Store add-on**: `StoreContext` app license contains an active add-on whose in-app offer token is `atlas_premium` (Store ID `9PJF82XG91GZ`). Packaged builds only.
- **Polar license key**: `atlas_core::license::activate` binds the key to the device through Polar's **public** customer-portal endpoints (`https://api.polar.sh/v1/customer-portal/license-keys`). The Polar org id is injected at build time (`ATLAS_POLAR_ORG_ID`) and is **public in the repo** — the MSIX script defaults it to `eec2eec8-cbfd-4967-ba65-ca98e824cce0` (`scripts/build-windows-msix.ps1:43`). Validated on every launch; works offline for **14 days** after the last successful check (`OFFLINE_GRACE_SECS`). An explicit rejection always beats the grace window.

**Key flow (verified):** copy the key from the Polar email → run **Activate license key** from the command palette (reads the clipboard) → run **Deactivate license on this device** to free the slot for another PC. The saved key lives in `license.json` in the config directory (write-then-rename, so a crash never leaves a half-written license). Device limits are set per product in Polar, not in the app.

**Layer 3 — soft limits, honestly labelled.** The daily conversion counter is `usage.json` in the config directory (`crates/atlas-core/src/usage.rs`, verified). Its own doc comment: "Soft limits by design: the counter lives on the user's machine, so it only paces honest use." It counts only files actually created and resets at local midnight. Premium builds never read or write it.

**The fairness rules (verified, `docs/build-editions.md`):**
- Limits reject the whole action before it changes state or files; the UI explains the restriction with an informational toast.
- Existing panes, profiles, and connections above the limit are **never closed, hidden, deleted, or locked away** — the limits only stop adding more. Switching/deleting existing profiles, renaming/removing connections, individual conversions, and individual renames still work.
- Nothing is silently deleted, truncated, or locked away.

### 2.3 Regional pricing (verified in code)

`license/mod.rs` keeps a `STORE_PRICED_REGIONS` list, synced with `STORE_REGION_CENTS` in `website-edge/api/worker.ts` (i.e. the website is a separate codebase with a Cloudflare Worker — not in this repo). Store add-on price is **$8.49** in one group (KH, GE, DZ, AR, EG, ID, KZ, MA, PH, TN, TR, UA, **VN**) and **$6.49** in another (ET, GH, BD, KE, NP, NG, TZ, UG, IN, PK, LK), versus **$13.99** via Polar globally. **Vietnam is in the $8.49 Store group** (~220k VND). Manh's TransPeek Pro target (99k–199k VND, ~$3.80–$7.60) is below both Atlas prices — worth a deliberate decision, not an accident (see §5).

### 2.4 License trade-offs, stated honestly

- **Anyone can build the Full edition from source** (`cargo build --release` = no limits). Atlas does not pretend otherwise. What you pay for is the packaged, auto-updating Store build, the license key convenience, and funding independent development — not a secret. This is the exact same position as TransPeek mac (AGPL): the client-side Pro lock is bypassable by anyone who builds from source, and the paying users are the ones who want convenience.
- **Polar is the merchant of record**: it takes the money, remits VAT/GST, handles refunds and chargebacks, and holds the keys. The app talks to Polar directly; Atlas runs no license server of its own. The only thing shipped in the app is a public org id.
- **Trademark carve-out**: name + logo are not under AGPL, so a fork cannot ship as "Atlas".
- **"Founding License" framing**: an early-buyer lifetime deal that includes the final 1.0 license — urgency + reward for early supporters, and a second "Lifetime Pro" supporter tier above it (10 PCs, future major upgrades).

## 3. The website (atlasnative.com)

### 3.1 What is verified (fetched text, 2026-12-10)

Structure of the homepage:
1. **Hero**: "The file manager at the speed of thought." + "Native, GPU-accelerated and local-first. For Windows and Linux." + "Open source on GitHub" link.
2. **Feature sections, one per idea, each with a short punchy headline + one-line description + a large screenshot**: "Blink and you miss it" (startup), "Faster where it counts" (benchmarks vs Explorer), "Find anything, instantly", "Convert anything", "Searchable menus", "Every view you need", "Drop zone", "Tabs & splits", "Locked, when it matters", "Tag it, find it", "Inside every archive", "Space, reclaimed", "Every server, one sidebar", "Make it yours", "Preview anything".
3. **Extensions section**: "Extend what you love. Optional, local and sandboxed."
4. **Pricing**: "Free to start. Better if early." — Free vs Founding License $13.99, with the exact limits listed; "Prefer the Microsoft Store? Premium is also available there as an add-on, billed by Microsoft."
5. **FAQ that answers objections**: Can I download now? Is it open source? How much will it cost? Does it collect my data? Linux/macOS?
6. **Footer**: Privacy, Terms, Resources, "© 2026 Atlas. All rights reserved."

The /download page: free limits restated, Store + Linux install commands, and a "Already have a license key?" section explaining activation in 2 sentences ("copy the key, open the command palette and run Activate license key"). The /benchmarks page: full methodology, hardware, medians, and a "Source availability" note pointing at GitHub.

Content strategy worth noting: **numbers as proof** (53 ms, 48 ms, 100× — with hardware and run counts disclosed), **objection-handling FAQ**, **no account wall anywhere**, and **every claim links to either the Store, GitHub, or the benchmarks page**.

### 3.2 What creates the Windows 11 touch/hover feel — verified vs inferred

**Verified — the site's visuals are the app's visuals.** The marketing screenshots (2560×1440, viewed directly) are dark, near-black, with huge white sans-serif headlines ("Two folders. Side by side.", "Every command, one search away.", "Convert in place.", "Open Atlas with Win+E.") and the app window beside/behind them. The site's look is the app's look: very dark surfaces, thin subtle borders, ~10px rounded corners, one strong orange accent ("Atlas Ember"), generous spacing, muted gray secondary text. The "feel" the user perceives comes first from this visual system, not from a web trick.

**Verified — the app itself uses real Windows 11 materials.** CHANGELOG 0.1.6: "Windows 11 glass windows pause blur while dragging or resizing to eliminate drag lag (#6), and Windows 10 uses the legacy blur material." And 0.1.7: a custom accent color updates "the sidebar active highlight and ink, list/table active selection, links, and drag targets with dark/light contrast adjustments." So the Fluent feel in the app is Mica/glass blur + a single accent color applied consistently to every interactive state.

**Inferred — the website's hover/motion layer.** The site's exact CSS (hover glow, backdrop blur, scroll reveals, card lift) could **not** be verified: the site source is not public (the license code references a separate `website-edge/api/worker.ts` codebase), and a text fetch cannot show styling. What is standard for this look — and what to try, labelled as inference, not Atlas's implementation — is: dark theme + `backdrop-filter: blur` glass cards, a radial-gradient glow that follows the pointer (the "Windows 11 hover" signature), `transform: translateY(-2px) scale(1.01)` on card hover with a ~150 ms ease, gradient hairline borders, huge display type, and scroll-triggered fade/slide reveals with one feature per viewport. **A live browser look is still needed to confirm Atlas's exact recipe.**

### 3.3 What NOT to copy from the website

- Do not try to clone the site pixel-for-pixel: its source is not public, and its power is the content strategy (proof numbers + objection FAQ + one feature per screen) more than any single CSS trick.
- Do not copy the "Founding License" name/price blindly — the framing is copyable, the number ($13.99) belongs to Atlas's market.

## 4. The app UI — what I saw (4 screenshots viewed directly)

Files viewed (sparse clone of the repo, `docs/images/screenshots/`): `atlas-store-01-split.png` (split panes + tabs), `atlas-store-05-palette.png` (command palette), `atlas-store-04-convert.png` (radial converter), `atlas-store-10-settings.png` (settings + Win+E).

**Design tokens (observed, consistent across all 4 shots):**
- Near-black background; dark panels with thin, low-contrast borders; ~8–10px corner radii on the window, panels, and cards.
- One accent only: orange/amber ("Atlas Ember" theme). Used sparingly and consistently — selection, primary button ("Convert .png"), toggles (on state), drive-space bars, the "Convert · 7" pill.
- Typography: clean sans-serif; large white primary text; small muted-gray secondary text; section labels in tiny caps ("PLACES", "BOOKMARKS", "DRIVES", "NETWORK").
- Density: roomy rows, generous padding; information is grouped, not crammed.

**Layout (observed):**
- Left sidebar in sections: Places (Home/Desktop/Documents/Downloads/Pictures/Music/Videos/Recycle Bin) → Bookmarks → Drives (each with a free-space bar) → Network (OneDrive, Add cloud drive) → Drop Zone box at the bottom ("Drop files here, then navigate freely").
- Top: tabs with close buttons + new-tab button; below, a breadcrumb path bar (`C: › Atlas Demo › Studio`) with back/forward/up/star; Details columns (Name / Size / Modified / Type) with a filter icon.
- Bottom-right of each pane: a small view-switcher cluster (grid/list/details icons + counts).
- Grid view: image thumbnails; the selected item is a solid orange card with the filename underneath.

**Interactions (observed):**
- **Command palette** (`Ctrl+Shift+P`): centered modal, search box on top, grouped results ("Tabs and panes", "View"), each row shows its shortcut on the right ("Ctrl+B", "None"), footer shows result count + key hints (↑↓ navigate, Enter use, Tab expand, Esc close). A floating preview card follows the hovered command and shows its title + shortcut — hover previews everywhere.
- **Radial converter**: a circular pie menu (PNG / ICO / WebP / GIF / PDF / TIFF / BMP around a center) plus a detail panel (JPG → PNG, Engine, Output, Maximum size, Save to) and one big orange action button. Touch-friendly and mouse-friendly at once.
- **Searchable settings**: 53 settings, tabbed (General / Appearance / Files & navigation / Layout / Performance / About), Global Zoom slider (125%), theme picker ("Atlas Ember"), language picker with "hover a language to preview it". Hovering a setting shows a floating description card with its toggle ("Open Atlas with Win+E", "Autosave session on exit").
- **Searchable everything**: right-click any file and type; every shortcut is searchable and remappable in Settings.

## 5. Lessons mapped to Manh's projects

### 5.1 SeekZip first — file-manager UI + Premium

| Lesson | Copy? | Why / how |
|---|---|---|
| Dark theme + one strong accent + rounded corners + thin borders | **Yes** | The cheapest high-impact change: it is a token system (background / surface / border / accent), not a rewrite. SeekZip already has a minimal main window; apply the tokens there first. |
| Sidebar sections with drive-space bars (Places / Bookmarks / Drives / Network) + Drop Zone | **Yes, adapted** | SeekZip is an archiver, not a full file manager — but its main window is a file browser. A sidebar with Places + Drives (with free-space bars) + a Drop Zone for archives maps 1:1. |
| Five views per pane (Grid / List / Details / Miller / Tree), tabs + splits, session restore | **Partially** | Copy the *idea* (per-pane view memory, tabs, session restore); do not copy all five views at once. SeekZip's open Premium cut-list question is exactly this decision — use Atlas's list as the menu to choose from, and cut the rest to Premium or later. |
| Command palette (`Ctrl+Shift+P`) + searchable settings + searchable menus | **Yes** | High perceived polish, small code. A palette that lists every action + shortcut is the fastest way to make an app feel professional. |
| Radial (pie) menu for a frequent action | **Yes, one place** | Atlas uses it for format conversion; SeekZip's equivalent is archive-format choice (ZIP/7Z/TAR…) or the Extract action. One radial menu, not five. |
| Hover preview cards (command / setting / language) | **Yes** | Cheap, delightful, and it teaches the UI without a manual. |
| Quick Look on Space + Drop Zone | **Yes** | Already on SeekZip's radar (Quick Look multi was in the Premium cut-list discussion). Atlas confirms it is a core expectation, not a premium extra. |
| Publish real benchmark numbers vs the incumbent, with methodology + hardware | **Yes** | SeekZip's core already equals 7-Zip with byte-identical output — that is the same story as Atlas vs Explorer (100×). Publish it the same way: medians, hardware, method, on the website + README. |
| The Pro gating pattern (§2.2) | **Yes** | Compile-time baseline + runtime entitlement + soft limits + "never lock away existing data". For SeekZip Premium, gate by **caps on countable things** (Atlas: 2 panes / 2 profiles / 1 cloud / 10 conversions / 25 renames) — not by removing core features. The exact cap list is Manh's open decision; do not invent it here. |
| Polar license keys as the payment backend | **Yes, evaluate** | No server to build: Polar is merchant of record (payment, VAT, refunds), keys are the credential, org id is public. For SeekZip on macOS this is the most direct equivalent of Atlas's Polar flow. (Store alternative on Mac would be the App Store / Paddle; on Windows, the Microsoft Store add-on.) |
| Rust + GPUI stack | **No** | Do not rewrite. The portable lesson is the *pattern* (native OS primitives + virtualized GPU rendering + measured perf), not the stack. SeekZip is Swift/SwiftUI; TransPeek is Swift/WinUI/Kotlin. |
| The exact Pro limits (panes/profiles/cloud) | **No** | They are file-manager-specific. Copy the *gating pattern*, choose SeekZip's own caps. |
| The website pixel-for-pixel | **No** | Source is not public; copy the *content strategy* (§3.1) instead: hero + one feature per screen with a big screenshot + proof numbers + objection FAQ + one paid tier. |

### 5.2 TransPeek Pro second — one-time purchase model

| Lesson | Copy? | Why / how |
|---|---|---|
| Edition pattern: compile-time baseline + runtime entitlement | **Yes — it is the full implementation of Manh's existing idea** | Manh already plans Pro as a flag (`ProGate.wordSyncEnabled`, same pattern as Atlas's `edition::current()`). Atlas shows the complete version: a `free` build flag, an `ENTITLED` runtime bool set only by a verified license, `check()` before state changes, and tests for both editions (`cargo test -p atlas-model --features free edition::tests`). |
| Polar license keys (public org id, public endpoints, key = credential, 14-day offline grace, activate/deactivate per device) | **Yes, evaluate as the Pro backend** | This is the ready-made answer for selling a one-time Pro key on macOS/Windows without building a server. The activation UX (copy key → command palette → Activate; Deactivate frees the slot) is directly portable to TransPeek's Settings/panel. |
| "Founding License" framing + "upgrade once, no subscription" copy | **Yes** | A lifetime early-buyer tier with a name and a deadline-free price creates urgency without a fake countdown. Manh's Pro is already one-time (~99k–199k VND); naming the launch tier "Founding" and including future 1.0 is the Atlas move to copy. |
| Regional pricing (VN $8.49 Store vs $13.99 Polar global) | **Consider** | Atlas charges *less* in Vietnam via the Store ($8.49 ≈ 220k VND) than globally ($13.99 ≈ 365k VND). Manh's 99k–199k VND is below both — a deliberate low price is fine, but it should be a decision, not a default. Also note: the Store add-on needs Partner Center setup; Polar needs only an account + product. |
| Soft limits + "never lock away existing data" + toast explanations | **Yes** | Directly applies to TransPeek Pro gating (e.g. the live scroll re-translate Pro feature): when off, fall back to the free one-shot; never delete or hide what the user already has; explain the limit in the UI. |
| Microsoft Store add-on as the Windows purchase path | **Yes, for Windows** | TransPeek-Windows already plans Velopack/GitHub distribution with the Store postponed — the Store add-on is the natural later step, exactly as Atlas does it (free Store app + paid add-on). |
| AGPL honesty (build-from-source = Full) | **Already true — keep stating it** | TransPeek mac is AGPL-3.0 like Atlas. Do not pretend the lock is unbreakable; sell convenience + support + the Store build, and keep the trademark (name/logo) out of the AGPL grant, as Atlas does. |
| Free core stays genuinely free | **Yes — matches Manh's settled philosophy** | Atlas gates only 5 countable caps; tabs, views, search, previews, themes are untouched. Same test as Manh's: removing it must not make free feel broken. |

### 5.3 Website lessons for both projects (copy the strategy)

1. One page, one story: hero (one sentence) → one feature per screen (short headline + one line + big screenshot) → extensions → pricing (one paid tier, limits listed honestly) → FAQ that answers the 5 objections → footer.
2. Numbers as proof, with methodology: medians, hardware, run counts, and a link to the full report. SeekZip's 7-Zip parity and TransPeek's OCR/TTS claims should be presented the same way.
3. No account wall, ever. "Free forever, no account" is on the homepage and on the download page.
4. The download page teaches activation in 2 sentences. TransPeek's Pro activation should be that short.

## 6. What is still unverified / needs a live look

- **Website hover/CSS implementation** (exact glow, blur, motion): not verifiable from text fetches; site source is not public. Needs a live browser look before copying any specific effect. What is verified is the structure, copy, and the screenshot-based visual system (§3).
- **Lifetime Pro price**: the tier exists (10 PCs, future major upgrades — ToS 2026-11-05, /download) but no price was shown on any fetched page.
- **Polar setup details for Manh** (account, product + license-key benefit setup, fees, VN payout): not researched — needs a Polar check before committing to it as the Pro backend.
- **Atlas's live behavior** (activation flow, toast copy, offline grace in practice): verified in code, not run live — the app was not installed or run.
- **Manh's live test of the Xiaomi scroll model / T2S retest / confetti + highlight builds**: unchanged, still awaiting him (separate threads, not part of this report).

## Appendix — evidence index

| Claim | Source |
|---|---|
| Repo: 662 stars, 240 commits, AGPL-3.0, created 2026-11-04, 7 releases | github.com/neondeex/atlas-filemanager (fetched 2026-12-10) |
| Free vs Founding $13.99, limits (2 panes / 2 profiles / 1 cloud / 10 conversions / 25 rename), 5 PCs, lifetime, 1.0 included | atlasnative.com/#pricing; README Install section |
| Lifetime Pro: 10 PCs, future major upgrades (price not shown) | atlasnative.com/terms-of-service (2026-11-05); atlasnative.com/download |
| Build editions: `free` cargo feature, runtime entitlement, 5-limit table, soft `usage.json` | `docs/build-editions.md` (repo) |
| Edition core (`BUILD`, `current()`, `check()`, tests) | `crates/atlas-model/src/edition.rs` |
| License: Store `atlas_premium` / `9PJF82XG91GZ`, Polar endpoints, 14-day grace, `license.json`, regional pricing incl. VN $8.49 | `crates/atlas-core/src/license/mod.rs`, `polar.rs`, `store.rs` |
| Polar org id public in repo | `scripts/build-windows-msix.ps1:43` |
| Daily counter is soft by design | `crates/atlas-core/src/usage.rs` |
| Benchmarks (48 ms / 100×, 53 ms warm, hardware) | atlasnative.com/benchmarks; README Performance |
| Version 0.1.10 (2026-12-05); glass blur / accent color notes | `CHANGELOG.md` (§0.1.10, §0.1.7, §0.1.6) |
| App UI (dark + orange "Atlas Ember", sidebar sections, palette, radial converter, searchable settings, hover preview cards) | Screenshots viewed directly: `docs/images/screenshots/atlas-store-01-split.png`, `-05-palette.png`, `-04-convert.png`, `-10-settings.png` |
| Extensions (declarative `extension.toml`, marketplace registry) | `docs/extensions.md` |
| Website structure (hero → features → extensions → pricing → FAQ → footer) | atlasnative.com/ (fetched 2026-12-10) |
| Website CSS/hover implementation | **Not verified** — site source not public; needs a live browser look |

## 7. Follow-up 2026-12-10 — Polar as the Pro backend: does it work for a Vietnam seller?

> Researched 2026-12-10 to close the §6 gap ("Polar setup details for Manh: not researched"). Sources: Polar's own supported-countries page (https://polar.sh/docs/merchant-of-record/supported-countries) for the Vietnam answer; fee figures from Polar's pricing page as quoted by third-party reviews that re-checked it in Dec 2026 (shortlisted.tools, paymentreview.com, creem.io) — **verify the fees on polar.sh/pricing before signing up**, they changed once already (4% + 40¢ → 5% + 50¢ on 27 May 2026).

### 7.1 Verdict: yes, Polar works for Manh — and that is not obvious

- **Vietnam is on Polar's payout list** (118 countries, via Stripe Connect Express). Polar's own page says explicitly: "Stripe Payments doesn't need to be available in your country" — Polar is the merchant of record and charges the customer; Connect Express is only the payout rail. Stripe itself does **not** support businesses based in Vietnam, so a direct Stripe setup would have needed a US entity workaround; Polar removes that.
- **No monthly fee to start.** Starter: $0/month, 5% + 50¢ per sale. Pro ($20/mo, 3.8% + 40¢) only pays for itself above ~$1,400/month in sales — far above Manh's early volume, so Starter is the right start.
- **License keys are a native benefit**, not an add-on: brandable prefix, activation limits, expiry for one-time purchases, auto-revocation when a subscription ends, validated through Polar's public API / customer portal (`https://api.polar.sh/v1/customer-portal/license-keys`) — exactly the flow Atlas uses, so the Atlas code in §2.2 is a working template, not just an idea.
- **Getting paid:** manual withdrawals, $10 minimum (USD), 7-day settlement delay for organisations created on or after 12 May 2026, payout reaches the bank 4–7 business days after withdrawal. Stripe payout fees pass through at cost: $2 in any month with a withdrawal + 0.25% + 25¢ per payout + 0.25%–1% currency conversion. Account review before the first payout (product + checkout + identity verification with ID + selfie via Stripe Identity) can take up to 14 days — start it early, not on launch day.
- **Caveats from reviews:** payouts stay off until the account passes review and later reviews as sales grow can hold payouts again; Trustpilot reviewers (1.7/27) mostly complain about held funds/offboarding. Treat as a risk to know, not a blocker.

### 7.2 The fee math at Manh's price — the fixed 50¢ bites

Manh's Pro target is 99k–199k VND ≈ $3.80–$7.60. Polar Starter, assuming a non-US card (+1.5% — most buyers):

| Price | Polar fee (5% + 50¢ + 1.5% intl) | Net before payout fees | Fee share |
|---|---|---|---|
| $3.80 (99k) | ~$0.75 | ~$3.05 | ~20% |
| $5.00 (~130k) | ~$0.83 | ~$4.18 | ~17% |
| $7.60 (199k) | ~$0.99 | ~$6.61 | ~13% |
| Atlas $13.99 (comparison) | ~$1.41 | ~$12.58 | ~10% |

The 50¢ fixed fee is the problem at a low price, not the 5%: at $3.80 it alone is 13% of the sale. Two honest options, Manh's call: (a) price toward the top of his range (199k) where fees are ~13%; (b) keep 99k as a deliberate low price and accept ~20% fees as the cost of the "cheap on purpose" positioning — the Atlas report §2.3 already notes his price is below Atlas's VN Store price ($8.49 ≈ 220k) by choice. Note Paddle and Lemon Squeezy now charge the same 5% + 50¢, so switching MoR does not fix the fixed fee; Dodo Payments covers more seller countries (176 vs 118) but was not evaluated on fees here.

### 7.3 What "yes, use Polar" would take (no account created yet)

1. Create a Polar account + product "TransPeek Pro" (one-time purchase) with a license-key benefit, activation limit = number of machines (Atlas: 5).

## 8. Archive engine vs 7zz — Atlas is weaker (added 2026-12-10)

> Researched 2026-12-10 to answer Manh's question "does Atlas use an engine as strong as our 7zz?" Sources: Atlas repo source read directly (commit `7f99acd`): workspace + atlas-core `Cargo.toml`, `crates/atlas-core/src/fs/archive/{mod,zip,tar,sevenz,rar}_backend.rs`, `fs/compress.rs`, `convert/{catalog,tools,process,native}.rs`, `README.md`.

**Verdict: no.** Atlas is not trying to be an archiver. Its archive support is "open an archive as a folder to browse/extract"; compression is plain ZIP only. The one place with 7zz-class power is that it **borrows the user's own installed 7-Zip**.

### 8.1 What Atlas uses (verified in code)

Read path — a read-only VFS layer, `crates/atlas-core/src/fs/archive/` (trait `ArchiveProvider`: list / read / extract, `write: false` by default):

| Format | Library | Read | Write |
|---|---|---|---|
| ZIP (.zip/.jar/.war/.ear) | crate `zip` 2 (pure Rust) | Yes | Only plain ZIP Deflate |
| TAR (.tar/.tgz/.tbz2/.txz) | `tar` 0.4 + flate2 / bzip2 / xz2 | Yes | Only repack tar/tar.gz |
| 7z (.7z/.cb7) | `sevenz-rust2` 0.21.0 (pure Rust) | Yes, incl. AES password read | **No** |
| RAR (.rar/.cbr) | Shells out to `UnRAR.exe` CLI (bundled next to exe → `C:\Program Files\WinRAR\UnRAR.exe` → PATH) | Yes; encrypted files are blocked outright (`PasswordRequired`, no password prompt) | No (RAR is proprietary; only WinRAR creates it) |
| .tar.zst | — | **Not supported**, polite error | — |
| ISO | README claims "browse inside ISO" but **no backend exists in code** (`archive_format`/`is_archive_extension` do not accept .iso) — the README claim does not match the code | — | — |

Create path — only two, both weak:
- `fs/compress.rs`: creates ZIP only, plain Deflate (`zip::CompressionMethod::Deflated`), no encryption.
- `convert/native.rs` `archive()`: repacks zip/tar.* → zip/tar/tar.gz by streaming directly, without extracting to disk (a good trick) — still only Deflate/gzip.

**Creating 7z borrows the user's 7-Zip:** `convert/catalog.rs:383-387` routes archive → 7z (and repacking rar/7z/cab/iso) to `external(Tool::SevenZip)`, i.e. it shells out to a `7z` binary the user installed (PATH + `Program Files\7-Zip` + `Atlas\tools`). Not installed → error "7-Zip is unavailable". **Atlas bundles no 7zz, no 7z.dll — its 7z power is Igor Pavlov's 7-Zip, installed separately.**

C/C++ libraries: only helper codecs — `bzip2` with `static` feature (embeds bzip2-sys, C code) and `xz2` static (embeds liblzma, C code); flate2 defaults to miniz_oxide pure Rust (inferred from the crate's default). The `unrar` crate is vendored but imported and unused (`use unrar as _;`) — dead code; RAR really goes through UnRAR.exe.

**Missing:** multi-volume (no code path; the `zip` crate does not support split either), creating 7z solid/LZMA2, any compression benchmarks (Atlas's published numbers cover folder opening, startup, and file copy only).

### 8.2 Vs 7zz (SeekZip's engine)

7zz is a **full archiver**: creates 7z with LZMA/LZMA2 + solid + AES-256 + BCJ filters, reads RAR/RAR5 with built-in code, supports multi-volume, and SeekZip bundles it so it works with nothing for the user to install. Atlas is the opposite: it reads 7z (via `sevenz-rust2` — which by its own docs.rs *does* support LZMA/LZMA2/solid/AES compression, but Atlas only uses the read path), creates only ZIP/Deflate, and pushes all heavy 7z work to an external 7-Zip. Short version: **on compression, Atlas is a class below 7zz — ZIP Deflate vs 7z/LZMA2 is a different league; on browsing/extracting archives inside a file manager it is good enough and well done.** SeekZip has nothing to learn about the engine here — 7zz remains the right choice.

### 8.3 What SeekZip *should* copy from Atlas (integration, not engine)

- **Archive-as-folder VFS**: parse the central directory once, index by folder, `list()` afterwards is O(entries in folder) with no disk touch — opening an archive feels instant.
- **BombGuard** (`bomb_guard.rs`): anti-zip-bomb limits — max 200,000 entries, 50 GiB total, 200× compression ratio, 48 levels deep. Copy the *pattern*, not Atlas's numbers: the 200× ratio check is the real bomb detector (legit game data is already compressed, ratio ~1–2×, so it passes), but the 50 GiB total cap would block a legit 100–200 GB game archive — e.g. a FitGirl repack unpacking to 100 GB+. SeekZip needs tiered limits: block on ratio/depth, warn-and-confirm (or a much higher, configurable cap) on total size, so large legit archives still open. (Corrected 2026-12-10 after Manh's question about GTA-sized archives.)
- **Stream repack** (no extract to disk) when converting between zip/tar/tar.gz.
- **Honesty about limits**: unsupported formats get a clear message ("zstd tar archives are not supported yet"), encrypted files show a locked state instead of crashing; and a clean split between the native read path and the external-tool fallback (7-Zip) for the rest.

Game archives in practice (for the BombGuard numbers above): GTA IV/V game data is **RPF** (RAGE Package File, proprietary, AES-encrypted — openable only by tools like OpenIV/CodeWalker, not by 7-Zip or SeekZip). What SeekZip users actually open for games is ISO disc images (7z reads ISO) and split repack archives (`.part1.rar` / `.001` — 7z handles them), whose unpacked total can exceed 100 GB. GTA VI has no PC version yet.

## 9. First impression: the introduction + UI/UX as a reference for SeekZip (added 2026-12-10, Manh's note)

> Manh: Atlas's opening introduction / user guide and its UI/UX are both worth referencing for SeekZip. Verified from the README (commit `7f99acd`, 255 lines) and the homepage (fetched 2026-12-10). No separate "Getting Started" doc exists — the README itself *is* the introduction and usage guide.

### 9.1 The introduction flow (README + website, same order)

The README introduces the app and teaches its use in one scroll, and the website mirrors the same order:

1. **Hero** — full-width app screenshot, one-line tagline ("The file manager at the speed of thought."), one-line description, download links (Store / Linux / Website / Benchmarks / Discord), language switcher (10 languages).
2. **Teaser** — a 2:28 video with sound (1080p60 MP4) embedded right under the hero.
3. **Performance first** — the speed claim comes before the feature list: benchmark table vs Explorer with methodology (hardware, medians, run counts) in a collapsible detail block.
4. **Features, each with a screenshot** — one idea per block (tabs/splits, fuzzy search, command palette, conversion, views, Drop Zone, archives, disk analyzer, cloud, vaults), short headline + one line + image.
5. **Install** — Store first, then Linux package managers, then AUR; one command per path.
6. **Keyboard Shortcuts table** — every shortcut listed, with the note that all of them are searchable and remappable in Settings.
7. **Build from Source / Project Layout / Contributing / License** — for developers, after the user-facing part.

### 9.2 UI/UX (already documented in §4–§5, flagged here as the reference)

Dark near-black + one orange accent ("Atlas Ember"), thin borders, ~8–10px radii; sidebar in sections (Places / Bookmarks / Drives with free-space bars / Network) + Drop Zone; command palette (`Ctrl+Shift+P`) with hover preview cards; radial pie menu for conversion; searchable settings with hover description cards; every shortcut searchable and remappable. See §4 for the observed tokens/layout and §5.1 for the copy table.

### 9.3 What SeekZip should take from this

- **Restructure SeekZip's README in the same order**: hero screenshot → short teaser video → proof numbers (the 7-Zip-parity benchmarks, with methodology) *before* the feature list → features with screenshots → install → shortcuts. A new user should learn what it is, why it is fast, what it does, and how to use it without leaving the README.
- **The website should mirror the README flow** (hero → one feature per screen → proof numbers → one paid tier → FAQ), not be a separate story.
- **UI tokens first**: adopt the dark + one-accent token system and the sidebar/command-palette patterns as the reference for SeekZip's UI work — cross-check against the existing UI-redesign report (`docs/RESEARCH/seekzip-ui-redesign-apple-style-20261111-1547/report.md`), whose direction still stands (minimal main UI; full redesign on a separate Premium branch).
- **Not verified**: whether the Atlas *app* has an in-app first-run onboarding tour — no onboarding screen appears in the README, the website, or the 4 screenshots viewed for §4. If Manh meant an in-app tour rather than the README/website introduction, that still needs a live look at the app.

### 9.4 The in-app onboarding guide — 11 interactive topics (verified 2026-12-10, Manh confirmed this is the screen he meant)

> Source: `crates/atlas-ui/src/ui/overlays/guide.rs` (`static TOPICS: [Topic; 11]`) and `getting_started.rs`, read directly; all titles/leads/steps below are the English locale strings (`locales/en.yml`, `guide_*`).

Atlas opens with a 3-step Getting Started pass — (1) Welcome: "Make Atlas yours." + profile name + 4 bento cards (Profile-ready workspace, Command palette first, Starter extensions, Desktop integrations); (2) Theme: "Choose your look." (pick a theme + icon theme, changeable later); (3) Workspace: "Tune the file manager." (view style, sidebar, preview panel, hidden files; "Nothing here is permanent."). Its last button is "Continue with tutorial", which opens the **Atlas guide**: 11 topics, each with a title, a one-line lead, and 2–3 steps. The guide is also reopenable from the command palette ("Getting Started").

| # | Topic | What it teaches (steps) |
|---|---|---|
| 1 | Find anything fast (Goto) | Open Goto with the shortcut; type a name, click a result or press Enter |
| 2 | Do anything (command palette) | Open the palette; type a word, press Enter |
| 3 | Change how files look (views) | Click a view button; group by type; show the preview panel |
| 4 | Work in two places (panes) | Split the window; open a new tab; close the extra pane |
| 5 | Convert a file | Click a file to select it; open Convert |
| 6 | See what fills your disk (analyze) | Right-click a drive in the sidebar; "Analyze and free space" |
| 7 | Protect a folder (vault) | Right-click the folder; "Protect with password"; unlock the same way |
| 8 | Organize with tags | Create a tag; add it to a file; click the tag to see its files |
| 9 | Use your cloud | Open "Network" in the sidebar; "Add cloud drive"; sign in |
| 10 | Make Atlas yours (themes) | Open Settings; click a theme; optional: download an icon theme |
| 11 | Add extensions | Open Extension Manager; install from Marketplace or from a file; enable it |

**How it works (verified in code) — this is the part worth copying:** the guide is *interactive, not a slideshow*. Each step is either a watched action (the app observes state and the action that caused it — e.g. it notices the Goto bar actually opened, or a pane actually split) or a read-only step (vault/cloud: just read). Its rule is stated in the UI: "Do each step your way: shortcut, menu or mouse. Atlas notices." — "Your turn. This moves on by itself." When the user performs the step by any route, the guide advances automatically; Skip/Next and a coach overlay (highlighting the target control) are available. It ends with "Well done!" + Finish.

**What SeekZip should take:** a first-run flow in the same two layers — (a) a short setup pass (profile/theme/tools, everything changeable later, Skip always available), then (b) an interactive guide over the ~11 things that make the app worth using, where each step is *done for real* in the app rather than read on a slide. For SeekZip the 11 topics would be its own core actions (open archive, extract, preview/Quick Look, create ZIP/7z, encrypt, split, browse in archive, search, drag-and-drop, settings, Premium). Order them by what a new user needs first, not by feature importance to the developer.
2. Copy Atlas's edition pattern (§2.2): build-time `free` baseline + runtime entitlement checked against Polar's public customer-portal endpoints, 14-day offline grace, `license.json` write-then-rename.
3. In-app activation UX: copy key → command palette / Settings → Activate; Deactivate frees the slot. Two sentences on the download page, as Atlas does.
4. Start the account review early (up to 14 days) and test the whole flow in Polar's sandbox before launch.
