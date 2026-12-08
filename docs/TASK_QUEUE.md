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
| REL-APP-GROUP | Create the real App Group (`group.<TEAMID>.seekzip`) and replace the placeholder `group.com.seekzip.app` in 4 places | Owner-side (`docs/RELEASE.md` §1.3). Until then the app falls back to plain `UserDefaults` and extensions cannot see engine settings. |
| REL-NOTARY | Notary profile `seekzip-notary` (one command on the Mac) | Owner-side (`docs/RELEASE.md` §1.4). `scripts/release.sh` expects this profile name. |
| REL-DISK | Free disk space on the Mac (~12 GB free on 2026-11-07; full Xcode needs ~15 GB) | Owner-side (`docs/RELEASE.md` §1.2). |
| REL-APPICON | Final AppIcon | 3 draft candidates in `AppIcon/` (X3 dark, Y1 light-white-shine, Y2 light-lavender) + shortlist U/I not yet uploaded. The project ships without an iconset — add `SeekZip/Assets.xcassets` with an AppIcon set before any release (`docs/RELEASE.md` §1, line ~246). |
| REL-FIRST-BUILD | First build in Xcode on the Mac + hand verification | `docs/RELEASE.md` §2 (browser, preview, nested, engine settings stick, CLI still builds, extensions appear in Finder). Expect small fixable issues. |
| REL-TAP | Create Homebrew tap repo `TranManhTuanLabs/homebrew-seekzip` and copy formula/cask with real SHA-256 after the first release | `docs/RELEASE.md` §1.5 + §7. Formula/cask already exist in `packaging/homebrew/` (SHA-256 placeholders). |
| REL-WORKFLOW | Build dispatch-only `release.yml` | After the first manual v0.2.0 launch (decision pending per 2026-11-28 sync). |

## OPEN — product decisions

| ID | Task | Notes |
|----|------|-------|
| PREMIUM-CUT | Premium cut list — decide which features the full redesign keeps vs cuts | Full redesign goes on a separate Premium branch (AGENTS.md §2). Proposal sent 2026-11-14 (per prior session, not in the repo); Manh has not replied. Silence is not agreement. |
| DIST-MAS | Mac App Store: yes/no, and when | Second distribution step after GitHub Releases + Homebrew (HANDOFF.md §8). Sandboxing affects engine bundling and file access. |

## OPEN — CI / engineering

| ID | Task | Notes |
|----|------|-------|
| CI-UNAR | Real-unar smoke test in CI (`brew install unar` in ci.yml) | CI only installs sevenzip; all XAD tests use fakes. Owner-side (workflow files are 403 via the connector). |
| GUI-LIVE-TEST | First real-Mac run of the GUI + heavy-file behaviour | GUI never run on a real Mac; 1M-entry behaviour unverified in the GUI (CLI lists 50k entries in 11.1 s). |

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
