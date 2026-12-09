---
date: 2026-12-09
title: "Commit the closing records inside the pull request, before the final check"
category: "git-workflows"
language: "both"
tags: [pull-request, commit-status, local-checks, roadmap, plan-status, merge, process]
root-cause: "The plan, roadmap and state records were left for after the merge; any commit after the final check changes the head and voids the posted commit status"
severity: "P3"
---

# Commit the closing records inside the pull request, before the final check

## Problem
After stdata360 PR #5 was merged, the plan was still `active`, the roadmap feature `active` and the state file said "V11 running". Main takes no direct commits, so a second pull request (#6) was needed only for four record files.

## Root Cause
The repository has no automatic checks; a full local run on the exact head commit, posted as the commit status `local/pilot-checks`, is the check. Updating records after that run would move the head and leave the posted status on an older commit, so the records were postponed past the merge.

## Solution
Order at pull request time (as PR #3 did):
1. Finish code and tests; owner checks done.
2. Commit the closing records on the feature branch: plan `status: completed` and `completed-date`, roadmap feature `done` (through `@cg-roadmap`), work report and active state with the expected merge.
3. Push; run the full check from the GitHub raw address of that head; post the commit status and PR comment.
4. Merge with a merge commit; then ClickUp to done.

If a check fails and code changes, update the records in the same fix commit.

## Prevention
Treat "records say completed" as part of the definition of done for the pull request, not a post-merge step.

## Related
- PR #5 and PR #6 in GPID-WB/stdata360
- [A proxy that blocks the network also blocks net install](../testing-patterns/2026-12-09-network-blocking-proxy-also-blocks-stata-net-install.md)
