# Git / CI Build Setup

## Branch-deletion cleanup

- Workflow: `.github/workflows/cleanup-branch-prereleases.yml` (on `main`, the default branch, so the `delete` event can run it).
- Trigger: GitHub `delete` event with `ref_type == branch` — i.e. when a branch is deleted.
- Action: deletes every pre-release whose `target_commitish` is the deleted branch and whose tag ends with `-branch`, together with its tag (`gh release delete --cleanup-tag`).
- Scope guard: stable releases, pre-releases targeting other branches, and the default branch are never touched. If no matching pre-release exists, the workflow succeeds with a log message.
