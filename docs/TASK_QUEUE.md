# Task Queue — SeekZip

> Status: **maintained** — executable work only. Created: **2026-12-09** (the repo
> had no TASK_QUEUE.md before; open work lived scattered in `docs/HANDOFF.md` §8
> and `docs/RELEASE.md`).
> State of product reality → `PROJECT_STATE.md`. Roadmap → `MASTER_PLAN.md`.
> History → `TIMELOG.md`. Name the session + repo for every deferred item.

## OPEN — first release (v0.2.0)

| ID | Task | Notes |
|----|------|-------|
| REL-DEV-ACCT | Apple Developer Program ($99/year) — confirm whether Manh has one | Owner-side. Without it: local "Sign to Run Locally" only, no notarisation, Gatekeeper blocks other Macs. See `docs/RELEASE.md` §1.1. |
| REL-APP-GROUP | Create the real App Group (`group.<TEAMID>.seekzip`) and replace the placeholder `group.com.tranmanhtuanlabs.seekzip` in 4 places | Owner-side (`docs/RELEASE.md` §1.3). Until then the app falls back to plain `UserDefaults` and extensions cannot see engine settings. |
| REL-NOTARY | Notary profile `seekzip-notary` (one command on the Mac) | Owner-side (`docs/RELEASE.md` §1.4). `scripts/release.sh` expects this profile name. |
| REL-DISK | Free disk space on the Mac (~12 GB free on 2026-11-07; full Xcode needs ~15 GB) | Owner-side (`docs/RELEASE.md` §1.2). |
| REL-APPICON | Final AppIcon | 3 draft candidates in `AppIcon/` (X3 dark, Y1 light-white-shine, Y2 light-lavender) + shortlist U/I not yet uploaded. The project ships without an iconset — add `SeekZip/Assets.xcassets` with an AppIcon set before any release (`docs/RELEASE.md` §1, line ~246). |
| REL-FIRST-BUILD | First build in Xcode on the Mac + hand verification | `docs/RELEASE.md` §2 (browser, preview, nested, engine settings stick, CLI still builds, extensions appear in Finder). Expect small fixable issues. |
| REL-TAP | Create Homebrew tap repo `TranManhTuanLabs/homebrew-seekzip` and copy formula/cask with real SHA-256 after the first release | `docs/RELEASE.md` §1.5 + §7. Formula/cask already exist in `packaging/homebrew/` (SHA-256 placeholders). |
| REL-WORKFLOW | Build dispatch-only `release.yml` | After the first manual v0.2.0 launch (decision pending per 2026-11-28 sync). |

## OPEN — product decisions

| ID | Task | Notes |
|----|------|-------|
| PREMIUM-CUT | Redesign scope — DECIDED by Manh 2026-12-20 | Branch `feature/extract-conflicts-search` DONE, CI #182 green 2026-12-20, plus 2026-12-21 batch (Manh: do all): legacy ZIP filename-encoding auto-detect (central-directory raw names, decoded-plausibility scoring, 7zz `-mcp`, manual override in More menu, codepage persisted on extract jobs), smart extraction (Extract All into archive-named folder when top level is messy, Settings → General toggle, default on), Open Recent menu (10 archives). Awaiting CI + live Mac test: 7 conflict sheet, 8 background search + debounce, 3 breadcrumb + Back/Forward, 5 multi-file Quick Look, safe UI polish (empty states, display-only inspector, password sheet, status counts, accessibility). Awaiting Manh live Mac test before merge; branch kept after merge. Main: toolbar tidy done 2026-12-20 (commit `87dea99c`, CI #176). Cut/deferred items with Muse advice live in the section below, pending Manh review. Free vs Premium DECIDED 2026-12-21: SeekZip is fully free for now, no Pro ideas yet — the full UI redesign (NavigationSplitView + sidebar + Table, Phase 1 of the 2026-11-11 research) is free on main, on its own branch after the current branch is live-tested and merged. |
| DIST-MAS | Mac App Store: yes/no, and when | Second distribution step after GitHub Releases + Homebrew (HANDOFF.md §8). Sandboxing affects engine bundling and file access. |

## OPEN — CI / engineering

| ID | Task | Notes |
|----|------|-------|
| CI-UNAR | Real-unar smoke test in CI (`brew install unar` in ci.yml) | CI only installs sevenzip; all XAD tests use fakes. Owner-side (workflow files are 403 via the connector). |
| GUI-LIVE-TEST | First real-Mac run of the GUI + heavy-file behaviour | GUI never run on a real Mac; 1M-entry behaviour unverified in the GUI (CLI lists 50k entries in 11.1 s). |

## NOT DOING / DEFERRED / CUT — pending Manh review (2026-12-20)

Manh asked for every previously cut item in one place to review himself,
with Muse advice on each. Numbers refer to the 2026-11-13 hard-items list.
Session: SeekZip side chat. Nothing here is scheduled; moving an item back
to OPEN needs Manh's explicit say-so.

| Item | Status | Muse advice | Why |
|------|--------|---------------|-----|
| 1 Table instead of List (column sort/resize) | Deferred | Defer, do not cut. Revisit after the first live Mac test (GUI-LIVE-TEST) and after branch items 7/8/3/5 land. | Sort menu already covers sorting; Table selection has bitten this app before (lost clicks), 50k-row performance needs class row models + stable IDs, macOS 26 focus behaviour unverified. Changing the list foundation before knowing how List behaves on a real Mac is blind risk. |
| 2 Sidebar (Open / Recent / Favourites) | Deferred | Defer, do not cut. If reopening recent archives matters sooner, add a light native-style Open Recent menu (last ~10 paths in UserDefaults) on main instead — cheap, low risk. | Real value is reopening recent archives + several archives at once, but there are no real users yet to prove that need; recent/favourites persistence + selection sync is a new error surface. |
| 4 Icon view + thumbnail cache + >5k fallback | Cut (near plan) | Keep cut. Revisit only on proven demand. | 7-Zip/WinRAR are list tools; thumbnails inside an archive mean temp-extracting every image (CPU/disk), cache invalidation and fallback logic. Pretty, not stronger. |
| 6 Full-screen slideshow | Cut | Keep cut. | Native Quick Look (Space) already presents images better; item 5 (multi-file Quick Look) replaces it. Building a viewer breaks native-first. |
| Column view (Finder-style) | Cut (2026-11-13) | Keep cut. | Needs AppKit NSBrowser bridging — the most expensive item in the redesign. Breadcrumb + Back/Forward (item 3, doing) covers deep browsing. |
| Gallery view | Cut (2026-11-13) | Keep cut. | Grid slideshow; same reasoning as item 6 — Quick Look covers image viewing. |
| Drag entry out to Finder (file promise) | Done in app, needs live test | Keep; verify on a real Mac with a large file before calling it finished. | Correction 2026-12-20: the app already drags entries out (`.onDrag` + `dragItemProvider`, extracted on demand when the drop lands) — it was listed as deferred from the 2026-11-13 plan but shipped in the post-M7 batches. Remaining risk is only large-file latency/temp disk. |
| Inspector panel (right-side metadata/preview) | Deferred (2026-11-13, not on main) | Defer. The inline preview panel already covers preview; an inspector adds layout state for metadata that is mostly in the list already. | Part of the full-redesign branch direction; main stays minimal. Revisit only with Table/sidebar if the full redesign resumes. |
| Drag entry between folders inside the archive (move) | Not done | Defer. Rename exists; move-by-drag is convenience, not core strength. | Needs internal drag/drop + archive rewrite on drop; error surface on the edit path that already works. |
| Own Dark Mode toggle | Cut | Keep cut. | HIG: appearance follows the system; a private toggle fights the OS setting. |
| Liquid Glass styling | Deferred | Defer until macOS 26 is the floor. | SeekZip supports macOS 14.6+; glass only exists on 26+, so it would be a second visual path to maintain. |
| Dual-pane (Windows-style two panels) | Cut (research) | Keep cut. | Research verdict 2026-11-11: Finder-like single browser fits macOS; dual-pane is a Windows idiom. |
| Create RAR archives | Impossible | Never. Extract-only for RAR, stated honestly in README. | No third party may create RAR without a RARLAB licence — the project's biggest deal-breaker, not a choice. |
| More CLI/MCP features | Closed (Manh, 2026-11-11) | Keep closed. 15 MCP tools + CLI are enough; agent value is in the CLI. | Differentiator is real but narrow; more tools dilute maintenance. |
| Multi-archive tabs | Deferred (2026-11-13) | Defer together with item 2 — same need, pick one when demand is real; prefer tabs over sidebar then (cheaper, familiar). | Each tab multiplies window state (archive, selection, navigation). No proven multi-archive need yet. |

## DONE

- [x] **M1–M7** (2026-11-07) — v1 complete: streaming listing, preview + nested, queue, create/edit/verify, XAD fallback engine, Xcode project + extensions + packaging. 101 tests.
- [x] **Post-M7 batches** (2026-11-08–11) — CI repair (NFD/@listfile), app completion, drag-out + Quick Look + chunked open, polish, hover/click fixes, Finder submenu (8 items), benchmark vs raw 7zz, Core + Finder batch. **108 tests** (commit `2cd86fcf`, 2026-11-10).
- [x] **Docs/workflow** (2026-11-16–12-05) — AGENTS.md rules, `[build-app]` gate removed, branch pre-releases (OFF by default), workflow-doc pair moved to `docs/TEST-BUILD-WORKFLOW-GITHUB/`, research reports.
- [x] **Status docs created** (2026-12-09) — `TASK_QUEUE.md`, `MASTER_PLAN.md`, `PROJECT_STATE.md`, `AI_CONTEXT.md`; AGENTS.md §11 status-docs rule; `HANDOFF.md` §2 updated past M7.

## Links

- [Project state](PROJECT_STATE.md)
- [Roadmap](MASTER_PLAN.md)
- [Agent handoff](HANDOFF.md)
- [Release guide](RELEASE.md)
- [Time log](TIMELOG.md)
