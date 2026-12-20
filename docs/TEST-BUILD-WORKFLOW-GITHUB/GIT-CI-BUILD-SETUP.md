# Git, CI Test & Build Workflow Setup (SeekZip)

> **Rule (2026-11-17, all repos): both workflow docs — this one and
> `BUILD-TEST-WORKFLOW-GITHUB-CI.md` — must be updated TOGETHER
> whenever the workflow changes: same round, same commit if possible,
> never deferred to later.**

The complete setup of git, the CI test workflow, and the app build workflow
for this repo — plus the history of what was changed and why, so a future
maintainer (or another AI entering this repo) can investigate a red run, fix
a failure, or change the setup without rediscovering everything.

SeekZip has a single workflow file (`.github/workflows/ci.yml`, two jobs).
There is no `release.yml` and no main pre-release automation — formal
releases are manual, see `../RELEASE.md`. Feature-branch pushes publish
their own pre-release (tag `v<version>.<run>-branch`, see §3). The CI
detail (how to read a red run, caching, gotchas) lives in
`BUILD-TEST-WORKFLOW-GITHUB-CI.md` — the same two-doc pair as TransPeek
mac and TransPeek-Windows.

Related docs:

- `BUILD-TEST-WORKFLOW-GITHUB-CI.md` — the CI workflow in detail
  (how to read a red run, caching, gotchas).
- `../BUILD_FROM_ZERO.md` — build the project from scratch, step by step
  (links here from §10).
- `../TEST-MATRIX.md` — the test matrix (fixtures, cases, expected
  results).
- `../ARCHITECTURE.md` — engine core, three frontends, module map.
- `../RELEASE.md` — the release checklist (manual releases).
- `../RESEARCH/seekzip-7zip-winrar-parity-20261106-1842/report.md` —
  why the official `7zz` engine, and the hard limits.

## 1. Git setup

### Repo

- GitHub: `TranManhTuanLabs/SeekZip` (public).
- Default branch: `main`. Feature work on a branch, `main` stays clean
  and green.
- Local clones:
  - Manh's Mac (primary):
    `/Users/manhtuan/Documents/AI-Agent-Workspace/AI_Workspace/SeekZip`.
  - This VM: `~/workspace/projects/seekzip/SeekZip-Transfer/repo/`
    (staging copy for pushes; its local git HEAD is stale — **GitHub
    `main` is the source of truth, never the local HEAD**; fetch the
    current file from `raw.githubusercontent.com` before editing it,
    and diff local vs main before pushing).

### Authentication

- Manh's Mac: SSH with an ed25519 key. Verify with
  `ssh -T git@github.com` — it must print `Hi TranManhTuanLabs`. SSH is
  preferred over HTTPS.
- The Muse GitHub App (connector) does NOT have Workflows permission: any
  call touching `.github/workflows/*` returns 403. Stop after the first
  403; do not retry the same call. Edit workflow files from Manh's Mac,
  or through the GitHub web editor (browser session) when Manh has
  explicitly allowed it. (The web editor is also unreliable for YAML —
  verify by reading the file itself after saving.)
- The connector CAN push text files: `github push-files` pushes many
  files in ONE commit (the old 403 only blocks the git/trees API, not
  this path). It cannot push binary files — those go through the browser
  web UI, one file at a time.

### How pushes are done (and the rules)

- **Push related files in ONE commit.** Prepare everything locally first
  (all files written, diff re-read, names/parameters checked consistent),
  then push the whole change as one commit. Never push related files
  one-by-one through the browser web editor — each web edit is 1 commit,
  so the repo passes through intermediate states where the code does not
  fit together and CI goes red mid-batch. (Exception: a binary file that
  the code needs must go first, alone, through the browser — the
  connector cannot push binary, and CI needs the file present to build.)
- Approval cards for connector pushes expire after 30 minutes. An
  expired/denied card only blocks that push — the code is not lost;
  re-push and a new card appears.
- **Branch strategy:** feature work on a branch, `main` stays clean and
  green. Before merging a branch into `main`, sync `main` INTO the branch
  first (merge main → branch), resolve conflicts ON the branch, get CI
  green on the branch, THEN merge. Never merge a stale branch straight
  into main.
- **"Foundation first, branch second":** if CI is red on both `main` and
  a branch, fix `main` FIRST.
- **Gate (milestone flow):** work locally → push one batch → CI green →
  Manh tests live on his Mac → ok / reports bugs → fix → only then move
  to the next milestone.
- **Always build (Manh 2026-11-18):** every code push builds the app
  artifact (see §3) — no more `[build-app]` commit-message gate. The gate
  was removed because the repo is public (Actions minutes are free) and
  forgetting the tag used to cost a whole second CI run. The `[build-app]`
  marker is now meaningless; do not add it to commit messages.
- **Docs-only changes never run CI** (see §2). `../TIMELOG.md` is
  updated locally after each batch and merged into the next code push —
  never committed on its own.

## 2. CI test workflow (`ci.yml`)

### At a glance

- Trigger: `push` and `pull_request`, on **all branches** (there is no
  `branches: [main]` filter — SeekZip works on feature branches before
  merging, so CI must run there too). `paths-ignore` for `docs/**`,
  `**.md` and `.github/workflows/**` on both triggers: docs-only and
  workflow-only changes never start a run.
- Runner: `macos-15` (Apple Silicon — matches the app's target platform).
- Two jobs, no concurrency group (unlike TransPeek, a new push does NOT
  cancel the run still going — rapid pushes can leave several runs in
  flight; the newest run carries all changes, so its result is the
  conclusive one).
- Job 1, `build-and-test` — runs on every code push:
  Checkout → Install 7-Zip engine (`brew install sevenzip unar
  xcbeautify`) → `swift build` (core, CLI, MCP, app) → Build Xcode
  project, Debug, unsigned (`xcodebuild -project SeekZip.xcodeproj
  -scheme SeekZip -configuration Debug build CODE_SIGNING_ALLOWED=NO`,
  piped through `xcbeautify` with `set -o pipefail`) → `swift test` →
  Generate test fixtures (`Tests/Matrix/generate-matrix.sh`) → Matrix
  smoke tests via the CLI (list/test/extract/verify/convert; zip-slip
  must exit 4; truncated archive must fail cleanly).
- Job 2, `build-app` — on every code push, and only after
  `build-and-test` passes (see §3).

### How tests run

- `swift test` runs the unit tests (108 tests green as of 2026-11-11).
  The VM has no Xcode/SwiftUI, so `swift test` there only builds
  core/CLI/MCP — **SwiftUI/API errors are only caught by CI** (macOS 15,
  Xcode 16.4, project in Swift 5 language mode).
- The Xcode project build step compiles the app AND both extensions
  (FinderSync, QuickLook) — a broken `project.pbxproj` or a bad
  Resources phase fails here, not in `swift build`.
- The matrix smoke tests use fixtures generated on the runner
  (`/tmp/fixtures`): plain ZIP, solid 7z, header-encrypted 7z (must fail
  without a password), truncated ZIP (must fail cleanly, no crash),
  zip-slip ZIP (extract must exit 4), big ZIP (`list --stream`), nested
  ZIP, preview, verify, convert ZIP → 7z. The full case list is in
  `../TEST-MATRIX.md`. Large fixtures (10 GB+, 1M entries) are
  generated on CI runners, never committed.

### Diagnostics: what reaches the CI log and what does NOT

- **Log policy: xcbeautify, never errors-only.** Do NOT configure the
  build to output only error lines. A failing test does not show up as an
  `error:` line — it shows up as `recorded an issue` plus a summary at
  the end of the log. Warnings can also be the clue. Filtering to
  errors-only would hide all of that context. `xcodebuild` output is
  piped through `xcbeautify` with `set -o pipefail` so a failing
  `xcodebuild` still fails the step (see §4, the false-green lesson).
- **Reading CI status via the GitHub API is allowed, reading CI logs via
  the API is blocked (403).** Poll status sparsely — 5–10 minutes apart,
  only while a run is running, then stop. Read logs in the browser when
  diagnosis is needed. Re-check roughly once a week whether API log
  reads are unblocked.
- **Rate limit only affects this VM.** Unauthenticated API calls share
  60/hour per IP with the whole VM host — expect 429s. It does NOT
  affect Manh's GitHub account. `raw.githubusercontent.com` is not
  rate-limited the same way.
- **CI is sometimes flaky:** unit tests occasionally fail or hang with no
  code change. A red run on a test step with no code change → re-run
  first, before reading code.
- **Runner capacity:** GitHub macOS runners sometimes run out of machines
  (a run sits queued, then is cancelled with 0 steps run — that is NOT a
  code failure). TransPeek hit this often in Nov 2026; SeekZip had not
  hit it as of 2026-11-11. A cancelled run with 0 steps is a capacity
  problem, not a red run — re-run it.
- **A red run that is only "cancelled" because a newer push superseded
  it is not a failure** — but `ci.yml` has no concurrency group, so
  supersede-cancels should not happen here; if a run is cancelled, check
  whether it was capacity (0 steps) before assuming anything.

### Caching

- There is **no caching** in `ci.yml`: every run does a fresh
  `brew install sevenzip unar xcbeautify` and a fresh `swift build`.
  Keep it that way unless runs get slow — the TransPeek rule (keep
  caches under ~80 MB) applies if caching is ever added.

## 3. Build workflow (app artifact + ad-hoc signing)

### Build steps (always run on every code push)

Job `build-app` (`needs: build-and-test`, `runs-on: macos-15`):

1. Checkout.
2. Install 7-Zip engine (`brew install sevenzip unar xcbeautify`).
3. Stage engines into `build/Helpers` (`bash scripts/package-engines.sh`
   — bundles the official macOS arm64 `7zz` 26.06 + `License.txt`,
   SHA-256 pinned; never download the engine from third-party mirrors).
4. Build app, Release, unsigned: `xcodebuild -project SeekZip.xcodeproj
   -scheme SeekZip -configuration Release build
   CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION=${{ github.run_number }}
   -derivedDataPath .build/xcode-derived | xcbeautify` (with
   `set -o pipefail`). `CURRENT_PROJECT_VERSION` is the CI run number,
   so About shows "Build CI #<number>" (hidden when it is "1", i.e. a
   local build).
5. Ad-hoc sign app and extensions (see below).
6. Zip app: `test -x .../SeekZip.app/Contents/MacOS/SeekZip` guard, then
   `ditto -c -k --keepParent .../SeekZip.app SeekZip-macOS.zip`.
7. Upload artifact: name `SeekZip-macOS`, retention 3 days (was 30 —
   Manh 2026-12-21; 3 is the top of his 1–3 day range because on
   `main`, pull requests, and feature branches with the preview OFF
   this artifact is the only download). The name does NOT carry the
   run number (unlike TransPeek's `TransPeek-macOS-<run>`) — each
   run's artifact is separate, but downloads from different runs share
   a name; always download from the newest green run.
   **DONE (2026-12-21):** the `ci.yml` edit landed on `main` in
   commit `d74a47b` (browser edit; the connector has no Workflows
   permission, 403) and was read back verified — YAML parses, every
   `- name:` line at indent 6, `retention-days: 3`, upload step
   `id: upload-app`, `actions: write`, final delete step under the
   same `PUBLISH_BRANCH_PREVIEW` gate, no `continue-on-error`.
   Still owed: the first code-push run under it (see §4).

### Ad-hoc signing — why, and its limits

- **Why:** macOS refuses an unsigned extension. The FinderSync and
  Quick Look extensions only load if the app is signed, so the build-app
  job signs them ad-hoc (`codesign --force --sign -`, each appex with
  its own entitlements first, then the app, then `codesign --verify
  --deep --strict`). Added 2026-11-11 (commit `8d00729`); verified by
  run #167.
- **Limits (Manh's decision, 2026-11-11: keep ad-hoc):** every build gets
  a new identity, so TCC permissions (Accessibility, Screen Recording)
  granted for one build do NOT carry over to the next, and the app cannot
  be notarized. First launch needs right-click → Open (or `xattr -cr`)
  to pass Gatekeeper. If live testing shows Finder does not load the
  extension with ad-hoc signing, the next step is a self-signed
  certificate (the TransPeek pattern) — not done yet.
- The $99/year Apple Developer membership is deferred; the notarize code
  is kept as a fallback.

### Artifact ≠ Release

- The artifact lives only on the Actions run page, expires after 3
  days (see the note in the build steps above), and notifies
  nobody. It is a test build, not a release. When a branch pre-release
  is published, the same zip is on the Releases page, so the duplicate
  artifact is deleted right after publishing (below).
- A real release is manual (tag + checklist in `../RELEASE.md`).
  There is no `release.yml`, no pre-release automation, and no
  auto-update feed yet (Sparkle comes with the release milestone).
- Manh's Mac has only Command Line Tools + Swift (no Xcode.app, ~12 GB
  free vs ~15 GB for Xcode) — **prefer a CI artifact over asking him to
  install heavy tools locally**.

### Branch pre-release (feature branches)

- A feature-branch push that goes green (both jobs) publishes its own
  pre-release, tag `v<MARKETING_VERSION>.<run>-branch` (e.g.
  `v0.2.0.123-branch`), zip `SeekZip-macOS-<run>-branch.zip` — the
  direct download link on the Releases page, so a branch build no longer
  needs a manual download from the run page. The version is parsed from
  `MARKETING_VERSION` in `SeekZip.xcodeproj/project.pbxproj` (the single
  source of truth) — never hardcoded in `ci.yml`.
- The build is ad-hoc signed (same as the artifact), NOT notarised —
  for testing only. The formal release stays manual (`../RELEASE.md`):
  signed + notarised DMG+ZIP, tag `v0.2.0`, created by hand. The branch
  steps do nothing on `main` or on pull requests (`if:
  github.event_name == 'push' && startsWith(github.ref,
  'refs/heads/feature/')`).
- Cleanup: a build deletes only older previews of ITS OWN branch —
  the filter reads the branch each release targets
  (`target_commitish` via the releases API + jq) and the tag pattern
  `^v<version>[.][0-9]+-branch$`; main's releases, another branch's,
  and `-saved` tags never match and are never deleted. The create step
  passes `--target <branch>` (the `gh release create` default would
  point at `main`) and is re-run safe (delete-tag-then-create, same as
  TransPeek).
- First preview appears on the next feature-branch CODE push (a
  workflow-only push does not trigger a run — `paths-ignore` above).
  Future branches created from `main` inherit the steps automatically.
- The artifact name stays `SeekZip-macOS` (no `-branch` suffix) — open
  question, not decided (2026-12-04).
- Preview toggle: the branch steps above only run when
  `PUBLISH_BRANCH_PREVIEW` is `'true'` in `ci.yml` (default `'false'`
  since 2026-12-05 — with it OFF, branches only upload the artifact).
- Delete-after-publish (Manh 2026-12-21, landed in commit `d74a47b`):
  a final step with the same `if:` as the publish step
  deletes this run's artifact (`gh api --method DELETE
  repos/<repo>/actions/artifacts/<id>`, id from the upload step's
  `artifact-id` output; needs `actions: write` in `permissions:`).
  Upload-then-delete, not skip-upload: if publishing fails, the
  artifact stays as the fallback download. No `continue-on-error` — a
  failed delete must show as a red run, not fail silently.

## 4. Intervention log (what was changed, when, why)

Chronological, so a future investigator can see the cause and the fix for
each recurring problem.

- **2026-11-07/08 — `ci.yml` created with two jobs (M7).** `build-and-test`
  on every code push; `build-app` gated on `[build-app]`, building the
  Release app unsigned with `CURRENT_PROJECT_VERSION` = run number.
  The Xcode project build step (Debug, unsigned) was added 2026-11-08
  after Manh added `brew install unar` + the step by hand — it found 3
  real bugs in a row (see `../TIMELOG.md`, "Post-M7 — CI repair").
- **2026-11-08 — False-green artifact, run #146 (commit `0b2e325`).**
  Run #146 reported SUCCESS on both jobs, but the artifact was only 306
  bytes: the Release build had actually failed (Swift type-check timeout
  in `BrowserView.body`), but the step piped `xcodebuild` through
  `| xcbeautify` and the Actions shell (`/bin/bash -e`, no pipefail)
  swallowed `xcodebuild`'s exit code — `ditto` then zipped a
  nonexistent `.app` without error. Fix: `set -o pipefail` before both
  `xcodebuild` commands + a `test -x .../SeekZip.app/Contents/MacOS/SeekZip`
  guard before `ditto`. Proven by run #147, which failed loudly in
  1m30s with the real type-check error. **Rule: after every green run,
  check the artifact is real (~5.6 MB), not just that the run is
  green.**
- **2026-11-08 — Body split (commit `c8e5802` [build-app]).** The
  type-check timeout was `BrowserView.body` being too complex. Fix:
  split `body` into 4 declarations (`renameRow`, `fileList`,
  `statusLine`, `@ToolbarContentBuilder mainToolbar`); `body` only
  assembles. The timeout never recurred after the split.
- **2026-11-08 — `.onKeyPress` saga (runs #149/#150 red, fix `d0ea047`,
  run #151 green).** `.onKeyPress(.space) { press in ... }` fails: the
  single-key form takes NO argument. `.onKeyPress([.space])` also fails
  (no Set overload). Fix: the plain zero-arg `.onKeyPress(.space)` form
  + a repeat guard in `QuickLookController` so a held Space does not
  re-extract the entry.
- **2026-11-11 — Docs-only changes ran CI (commit `5fdfbe6`).** `ci.yml`
  had no `paths-ignore` at all, while TransPeek's `test.yml` and
  TransPeek-Windows' `build.yml` both had it — two docs-only commits
  each ran a full CI run. Manh asked why. Fix (via browser): added
  `paths-ignore: ['docs/**', '**.md']` to `push` + `pull_request`,
  exactly like the other two repos. Deliberately did NOT copy
  `branches: [main]` — SeekZip works on feature branches before merging,
  so CI must run there too. The fix commit itself ran CI once (run
  #42924194175) — the last wasted run of this kind.
- **2026-11-11 — Ad-hoc signing (commit `8d00729`, via browser).**
  Added the ad-hoc sign step to `build-app` (appex ×2 with their
  entitlements, then the app, `codesign --verify`). Verified by run
  #167 (commit `2cd86fcf` [build-app], SUCCESS 5m35s): artifact
  `SeekZip-macOS` 5,669,731 bytes, sha256
  `fe0e7c5b8013212516762355d4f7d1251620255419d9354c9acb5538b85dbaad`,
  expires 2026-12-10.
- **2026-11-12/13 — Donate batch (commit `da01136`, run #173 SUCCESS
  2m02s).** The Xcode project build step validated the new Resources
  phase + `project.pbxproj` (the app had no Resources phase before).
  `build-app` skipped as expected (no `[build-app]` in the message).
- **2026-11-17 — `../RESEARCH/` added (commit `15c35785`, docs-only)
  and language-rule follow-up (commit `f4f5dd2b`, docs-only).** Both
  produced zero CI runs — the `paths-ignore` rule verified working
  (check-runs total 0). The follow-up reverted the Research link from
  `README.vi.md`/`README.zh-CN.md`: translations are only updated when
  Manh asks (language rule, 2026-11-17, all repos).

- **2026-11-18 — `[build-app]` gate REMOVED, always build (Manh;
  `ci.yml` commit `280a386`, same change in TransPeek mac `test.yml`
  `1932a47` and TransPeek-Windows `build.yml` `55ab3b2` + indent fix
  `12ae47a`).** Manh noticed the mac CI #228 took only 4m53s including
  the full app build and asked why every commit doesn't just build: the
  repo is public (Actions minutes are free), the build adds only a
  couple of minutes to a run that already happens, and forgetting the
  tag used to cost a whole second run. The `if:` line was removed from
  the `build-app` job, so it now runs on every push after
  `build-and-test` passes. The `[build-app]` marker is now meaningless
  — do not add it to commit messages. Lesson: browser YAML edits can
  silently break indentation (the Windows `build.yml` Publish step got
  18 spaces instead of 6, which made the YAML invalid) — ALWAYS verify
  a browser-edited workflow by fetching the file via the API and
  parsing the YAML before calling it done.

- **2026-11-18 — Branch runs can go GREEN with NO app if the branch
  carries a stale workflow (learned from TransPeek mac, run #233).**
  TransPeek's `feature/fast-read-feedback` was created before the
  always-build change, so it still had the old `test.yml` with the
  `[build-app]` gate; a commit without `[build-app]` passed tests but
  skipped Build/Sign/Zip/Upload, uploading only test results — no
  artifact to test. The same trap applies here: a SeekZip feature branch
  created before `ci.yml` commit `280a386` still has the old `ci.yml`
  with the `build-app` job gated on `[build-app]`, so its runs will pass
  tests but never build the app. The fix on TransPeek was syncing main's
  `test.yml` into the branch (commit `338fd5c`) plus a code change to
  trigger a run. Lesson: when a workflow changes on main, sync the
  workflow file into existing feature branches before relying on their
  runs — a green run does NOT guarantee an app artifact. Always check
  the run's steps/artifacts, not just its conclusion. A workflow-only
  push does not trigger a run (`paths-ignore`), so include a code change
  (or dispatch manually) after syncing.

- **2026-12-04 — Branch pre-releases, Option A (Manh; `ci.yml`,
  same change as TransPeek mac/Windows + SeeLess).** Manh chose
  branch previews NOW, unsigned builds, rather than waiting for the
  first formal release: feature-branch pushes that go green publish a
  pre-release (`v0.2.0.<run>-branch`, zip
  `SeekZip-macOS-<run>-branch.zip`), per-branch cleanup by
  `target_commitish`, `--target` the branch, re-run safe
  (delete-tag-then-create). Version parsed from `project.pbxproj`
  (`MARKETING_VERSION`, verified `0.2.0`); `permissions:
  contents: write` added (the file had none — `gh release create`
  needs it). `paths-ignore` gained `.github/workflows/**` (push +
  pull_request) so workflow-only edits never start a run. The change
  went on `main` (no feature branch exists); the branch steps do
  nothing on main itself, and future branches inherit them. The formal
  release stays manual and untouched; the repo's first releases will
  be unsigned branch previews. Artifact name `SeekZip-macOS` left
  unchanged (no `-branch` suffix — still open).

- **2026-12-21 — Artifact retention 30 → 3 days + delete duplicate
  artifact after branch pre-release (Manh; landed in commit
  `d74a47b`, read back verified; first run still owed).** Cause:
  every run kept a ~5.6 MB artifact for
  30 days, and a published branch pre-release made that run's artifact
  a pure duplicate. Prepared `ci.yml` change (exact patch handed to
  the browser session; connector cannot write workflows, 403):
  `retention-days: 30` → `3`, upload step gains `id: upload-app`,
  `permissions:` gains `actions: write`, and a final
  delete-artifact step (same `if:` as publish) removes the artifact
  only after the pre-release is published. Landed via the browser in
  commit `d74a47b` (functionally the prepared patch; only comment
  wording, the delete step's name, and `gh api -X DELETE` vs
  `--method DELETE` differ). Read back from `main` and verified:
  YAML parses, every `- name:` line at indent 6, `retention-days: 3`,
  `id: upload-app`, `actions: write`, delete step last under the
  same `PUBLISH_BRANCH_PREVIEW` gate, no `continue-on-error`.
  Verification still owed: the first code-push run under it — a
  workflow-only push starts no run (`paths-ignore`), and the preview
  is currently OFF, so expect artifact present with 3-day expiry on
  main/preview-OFF first; the delete path only fires on a
  feature-branch push with the preview ON (pre-release published,
  artifact gone).

## 5. Quick reference

- **Local checks before pushing:** `swift test` (core/CLI/MCP only on
  the VM — no SwiftUI), `swift build`. GUI/Xcode errors are only caught
  by CI.
- **Push:** related files in ONE commit via `github push-files`
  (manifest file, NUL-delimited, outside the source dir); binary files
  via the browser, alone, BEFORE the code commit that needs them.
  Workflow files (`.github/workflows/*`) only from Manh's Mac or the
  browser with his explicit permission (connector = 403).
- **After every push:** monitor the newest CI run to its conclusion and
  report green (with the artifact link + size) or really red — never
  wait for Manh to notice. A cancelled run with 0 steps run is a
  capacity problem, not a failure; re-run it.
- **A red run with no code change:** re-run first. If it stays red, read
  the failing step's log in the browser (API log reads are 403).
- **Need a testable app:** every code push builds one — download the
  artifact from the newest green run (`SeekZip-macOS`, ~5.6 MB); it
  expires after 3 days. If a branch pre-release was published for
  that run, the artifact is deleted — download the zip from the
  Releases page instead.
- **After any test or workflow change:** update BOTH workflow docs in
  the same round (cause, fix, verification status) — same rule as
  TransPeek; never defer the doc update to later.

## Links

- [Build from zero](BUILD_FROM_ZERO.md) (its §10 points here)
- [Test matrix](TEST-MATRIX.md)
- [Architecture](ARCHITECTURE.md)
- [Release guide](RELEASE.md)
- [Agent handoff](HANDOFF.md)
- [Research index](RESEARCH/README.md)
- [README](../README.md)
