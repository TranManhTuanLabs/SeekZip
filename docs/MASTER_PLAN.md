# Master Plan — SeekZip

> Status: **maintained** — the overall roadmap, updated as Manh decides each step.
> Last updated: **2026-12-09**. Created this date (the repo had no MASTER_PLAN.md
> before; the roadmap lived scattered in `docs/HANDOFF.md` §5 and `docs/RELEASE.md`).

## 1. Version

- Current: **0.2.0** (source of truth: `MARKETING_VERSION` in
  `SeekZip.xcodeproj/project.pbxproj`). **No formal release yet** — no Developer
  account, no signed/notarised build, no Homebrew tap.
- Releases: first release is manual v0.2.0 (see `docs/RELEASE.md`); a dispatch-only
  `release.yml` is built after the first manual launch. Branch pre-releases exist
  but the toggle is OFF by default.

## 2. Vision

SeekZip is a free, native macOS archive manager as strong as 7-Zip/WinRAR, with a
polished native interface: browse and preview archives before extracting, extract
only selected files, create/edit ZIP & 7z. The core is the real 7-Zip engine
(`7zz` 26.05, bundled) — measured head-to-head, it matches raw 7-Zip with
byte-identical output. Clean-room build: reference projects may be studied,
code is never copied.

## 3. Roadmap

- **M1–M7: done** (2026-11-07) — compile & CI, streaming listing, preview + nested
  archives, job queue, create/edit polish, XAD fallback engine, extensions &
  packaging. 101 tests.
- **Post-M7 completion: done** (2026-11-08–11) — CI repair, app completion (menus,
  New Archive, password prompt, drag-drop, sort), drag-out + Quick Look + chunked
  open, polish batches, hover/click fixes, Finder context menu (8 items), honest
  benchmark vs raw 7zz, Core + Finder batch (compression presets, extract staging,
  PATH lookup, progressive listing). **108 tests.**
- **Release v0.2.0: next** — first signed build on a Mac with full Xcode, then
  notarise + DMG/ZIP + Homebrew. Blocked on owner-side setup: Developer account,
  App Group, notary profile, disk space, final AppIcon (see `docs/TASK_QUEUE.md`).
- **Premium: undecided** — full UI redesign goes on a separate Premium branch;
  the cut list (which features are cut vs kept) is still open, Manh has not replied.
  Main keeps the minimal interface (Extract as the sole primary action, the rest in
  a More menu).
- **Later**: Mac App Store (second distribution step, after GitHub Releases +
  Homebrew); `release.yml` dispatch-only.

## 4. What is done (status by area, 2026-12-09)

| Area | Status | Evidence |
|---|---|---|
| Core engine (7zz wrapper, streaming parser, path safety) | **Shipped** (v0.2.0, unreleased) | M1–M2; benchmark vs raw 7zz byte-identical (2026-11-11) |
| Preview + nested archives | **Shipped** | M3; XAD-only preview fallback added in M7 |
| Job queue (pause/resume/cancel, safe creation) | **Shipped** | M4; 44 tests at the time |
| Create/edit/verify, checksums, Keychain passwords | **Shipped** | M5; 67 tests at the time |
| XAD fallback engine + routing | **Shipped** | M6; 89 tests at the time; extraction-only |
| Xcode project + Finder Sync + Quick Look extensions | **Shipped, unverified live** | M7; project validates but has never been built on a Mac with full Xcode |
| Packaging scripts + Homebrew formula/cask | **Shipped** (scripts + files) | M7; tap repo not created; SHA-256 values are placeholders |
| Finder context menu (8 items) | **Shipped** (code) | Post-M7 batch (2026-11-10–11); extension never run live |
| GUI (browser, preview, queue, settings) | **Shipped, unverified live** | Code in `Sources/SeekZipApp/`; never run on a real Mac |
| First signed release | **Not started** | Needs Developer account + App Group + notary profile (`docs/RELEASE.md`) |

## 5. Open items (working queue: `TASK_QUEUE.md`)

- First signed build + release v0.2.0 (owner-side setup first).
- Homebrew tap creation + SHA-256 values after the first release.
- Final AppIcon (3 draft candidates in `AppIcon/`, no final iconset).
- Premium cut-list decision (Manh has not replied).
- Real-unar CI smoke test (`brew install unar` in ci.yml).
- Dispatch-only `release.yml` after the first manual launch.

## Links

- [Work in progress / waiting](TASK_QUEUE.md)
- [Project state](PROJECT_STATE.md)
- [Agent handoff](HANDOFF.md)
- [Daily change log](TIMELOG.md)
- [Architecture](ARCHITECTURE.md)
- [Release guide](RELEASE.md)
