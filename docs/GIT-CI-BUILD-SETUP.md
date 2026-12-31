# Git / CI Build Setup

## Branch-deletion cleanup

- Workflow: `.github/workflows/cleanup-branch-prereleases.yml` (on `main`, the default branch, so the `delete` event can run it).
- Trigger: GitHub `delete` event with `ref_type == branch` — i.e. when a branch is deleted.
- Action: deletes every pre-release whose `target_commitish` is the deleted branch and whose tag ends with `-branch`, together with its tag (`gh release delete --cleanup-tag`).
- Scope guard: stable releases, pre-releases targeting other branches, and the default branch are never touched. If no matching pre-release exists, the workflow succeeds with a log message.

## Automatic capacity re-run

- Workflow: `.github/workflows/rerun-capacity-failed.yml` on `main` (the default branch). Its `workflow_run` trigger listens repo-wide for completed `CI` runs, so it covers `main` and every branch without syncing the watcher into each branch. Each branch still runs its own version of `.github/workflows/ci.yml`; sync `main` into a branch only before merging, per the branch-sync rule.
- Purpose: when a push `CI` run fails only because GitHub never gave a macOS job a runner, automatically re-run the failed jobs until a runner starts. SeekZip has two macOS jobs (`build-and-test`, then `build-app`), so the watcher waits for the whole run to complete and checks the failed job itself; an earlier job having run does not block re-running a later capacity-starved job.
- Guards: newest `CI` run on the branch, branch head still matches the run SHA, a cancelled job with no steps and no runner, and GitHub's exact “was not acquired by Runner of type hosted” annotation. Genuine code/test failures and superseded runs are never re-run.
- Limits: run age at most 48 hours; auto re-run stops before attempt 43, reserving 8 of GitHub's 50 re-runs for manual use; one watcher job polls for at most 5 hours 45 minutes because a `GITHUB_TOKEN` re-run may not retrigger `workflow_run`.
- Cost/visibility: the watcher runs on Ubuntu. While the repo is public this waiting is free; if the repo becomes private, revisit the design because watcher waiting time would bill as Ubuntu minutes.
- Status: added 2026-12-31 following the proven TransPeek Mac watcher; SeekZip's first real capacity failure is its live test.
