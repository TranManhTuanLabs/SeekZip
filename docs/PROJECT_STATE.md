# Project State — SeekZip

> Snapshot of the current state. Read this and you know where things stand.
> Created: **2026-12-09** (the repo had no PROJECT_STATE.md before; `docs/HANDOFF.md`
> §2 was the only status record and stopped at M7).
> Daily log: `docs/TIMELOG.md`. Work queue: `docs/TASK_QUEUE.md`.
> Roadmap: `docs/MASTER_PLAN.md`.

## 1. Overview (2026-12-09)

- **Version:** **0.2.0** (source of truth: `MARKETING_VERSION` in
  `SeekZip.xcodeproj/project.pbxproj`). No formal release yet.
- **Tests:** **108/108 green** (local `swift test`, 2026-11-11; no code changes since).
- **Last code commit:** `2cd86fcf` (2026-11-10) — Core + Finder batch (compression
  presets, extract staging, PATH engine lookup, progressive listing, Finder submenu).
- **Head on main:** `fccebdf3` (2026-12-05) — ci.yml branch pre-release toggle (default off).
  All commits since 2026-11-10 are docs/workflow only.
- **CI state:** not re-verified in this pass (latest known green per prior session;
  the workflow-runs API is not available to this agent). Do not claim a run number
  without checking it in the browser.
- **First real-Mac run:** never — the GUI, both extensions, signing, notarisation and
  the bundled helpers running sandboxed are all unverified until the first signed
  build on a Mac with full Xcode (see `docs/RELEASE.md` §0).

## 2. Done

- **v1 complete (M1–M7, 2026-11-07)**: streaming listing, preview + nested archives,
  job queue, create/edit/verify, XAD fallback engine, Xcode project + Finder Sync +
  Quick Look extensions, packaging scripts (`package-engines.sh`, `release.sh`),
  Homebrew formula + cask (in `packaging/homebrew/`).
- **Post-M7 completion batches (2026-11-08–11)**: CI repair (NFD/@listfile), app
  completion (menus, New Archive, password prompt, drag-drop, sort), drag-out +
  Quick Look + chunked open, polish batches, hover/click fixes, Finder context
  menu (8 items, all ticked by Manh), honest benchmark vs raw 7zz (core matches
  7-Zip, byte-identical output), Core + Finder batch (108 tests).
- **Docs/workflow (2026-11-16–12-05)**: AGENTS.md rules, `[build-app]` gate removed
  (always build), branch pre-releases (toggle OFF by default), workflow-doc pair
  moved to `docs/TEST-BUILD-WORKFLOW-GITHUB/`, research reports (parity, CLI/MCP,
  UI redesign).

## 3. Open

- **First signed build + release v0.2.0** (owner-side, `docs/RELEASE.md`): Developer
  account ($99/year, not confirmed), App Group placeholder (`group.com.seekzip.app`
  — create the real group with the Team ID prefix), notary profile
  (`seekzip-notary`, one command on the Mac), disk space (~12 GB free on 2026-11-07,
  full Xcode needs ~15 GB), final AppIcon (3 draft candidates in `AppIcon/`, no
  final iconset yet).
- **Homebrew tap**: repo `TranManhTuanLabs/homebrew-seekzip` not created yet
  (`docs/RELEASE.md` §1.5); formula/cask exist in `packaging/homebrew/` with
  placeholder SHA-256 values.
- **Premium cut list**: decision open — full redesign goes on a separate Premium
  branch; which features are cut vs kept is undecided (Manh has not replied).
- **CI**: real-unar smoke test needs `brew install unar` in ci.yml (owner-side;
  CI only installs sevenzip, XAD tests use fakes).
- **Dispatch-only `release.yml`**: to be built after the first manual v0.2.0 launch.

## 4. Known limitations (v0.2.0)

- Cannot create RAR (deal-breaker vs 7-Zip/WinRAR).
- GUI has never run on a real Mac; heavy-file behaviour (1M entries) is unverified
  in the GUI (the CLI benchmark lists 50k entries in 11.1 s).
- XAD engine is extraction-only; no creation/editing/verification/entry streaming.
- Passwords passed to `7zz` via `-p` are visible in the local process list
  (accepted, documented risk).
