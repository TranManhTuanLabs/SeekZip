# AI Context — SeekZip

> Context for an AI working in this repo. Working rules: `docs/AGENTS.md`.
> Current state: `docs/PROJECT_STATE.md` (snapshot) and `docs/HANDOFF.md` §2.
> Work queue: `docs/TASK_QUEUE.md`. Roadmap: `docs/MASTER_PLAN.md`.
> Created: **2026-12-09** (the repo had no AI_CONTEXT.md before).

## 1. What the app is

- **SeekZip**: free, native macOS (14.6+, Apple Silicon) archive manager — browse and
  preview archives before extracting, extract only selected files, create/edit ZIP & 7z.
  Tagline: "Find it inside. Extract only what you need."
- **Goal**: as strong as 7-Zip/WinRAR on macOS, with a polished native interface.
  The core IS the real 7-Zip engine (`7zz` 26.05, bundled): measured head-to-head,
  creating a 7z from 150 MB of text took 163.5 s vs 158.2 s for raw `7zz`, with
  byte-identical output. XAD (`lsar`/`unar`) is the fallback engine for legacy
  formats 7zz does not cover.
- Repo: `TranManhTuanLabs/SeekZip`, branch `main`, public.
- Current version: **0.2.0** (source of truth: `MARKETING_VERSION` in
  `SeekZip.xcodeproj/project.pbxproj`). **No formal release yet** — no Developer
  account, no notarisation, no signed build on a real Mac.

## 2. Stack

- **Swift 6, SwiftUI, macOS 14.6+ (Apple Silicon)**. SwiftPM core (`SeekZipCore`,
  CLI `seekzip`, MCP server `seekzip-mcp`) + Xcode project (`SeekZip.xcodeproj`:
  app + Finder Sync + Quick Look extensions).
- **Engines**: 7zz primary (bundled at packaging time, SHA-256-pinned),
  XADMaster fallback (extraction-only), libarchive deferred.
- **CI**: GitHub Actions (`ci.yml`) — every code push builds the app (no
  `[build-app]` gate since 2026-11-18); docs-only changes do not trigger CI;
  branch pre-releases exist but are OFF by default (toggle in `ci.yml`).
- UI language: English first; README is trilingual (EN/VI/ZH), other docs English.

## 3. Big decisions already made

- **v1 complete (M1–M7 + post-M7 completion batches, 2026-11-07–11)**: streaming
  listing, preview + nested archives, job queue, create/edit/verify, XAD fallback
  engine, Xcode project + extensions + packaging scripts, Finder context menu,
  compression presets, extract staging, PATH engine lookup, progressive listing.
  Tests: **108/108 green** (local, 2026-11-11; no code changes since).
- **Deal-breaker**: cannot create RAR (7-Zip/WinRAR can; needs a RARLAB licence).
- **Main window stays minimal**: only a topbar tidy-up (Extract is the sole primary
  action, the rest in a More menu). A full redesign goes on a separate Premium
  branch — Premium cut list still undecided (Manh has not replied).
- **Clean-room**: features and public contracts of reference projects may be studied;
  code is never copied. No GPL code.
- **Release**: first release is manual v0.2.0 (see `docs/RELEASE.md`); a dispatch-only
  `release.yml` is still to be built, after the first manual launch.
- **Distribution**: GitHub Releases + Homebrew first, Mac App Store later (undecided).

## 4. Key files

- Spec: `SPEC.md`. Architecture: `docs/ARCHITECTURE.md`. Test matrix: `docs/TEST-MATRIX.md`.
- Release guide: `docs/RELEASE.md` (first-build checklist). Research: `docs/RESEARCH/`.
- CI: `.github/workflows/ci.yml` (workflow files are 403 via the connector — edit
  via the browser or from a Mac).
- Status: `docs/HANDOFF.md` §2 (agent handoff — read first), `docs/PROJECT_STATE.md`,
  `docs/TASK_QUEUE.md`, `docs/MASTER_PLAN.md`, `docs/TIMELOG.md` (time log, not status).

## 5. The user

- **Manh**: speaks Vietnamese; not from an IT background, learning, vibecoding with AI.
  Wants the AI to teach gradually while working, and to correct a wrong technical term
  the moment he says it. Decides fast, wants end-to-end work, batches fixes into
  1 commit + 1 CI run + 1 test round.
