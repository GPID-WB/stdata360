---
date: 2026-12-09
title: "OneDrive sync can truncate log files that Stata rewrites quickly: run test folders outside OneDrive"
category: "environment-issues"
language: "Stata"
tags: [onedrive, file-sync, stata, logs, flaky-tests, run-folder, macos]
root-cause: "OneDrive replaced a file that Stata rewrote within a second with an older or partial version"
severity: "P2"
---

# OneDrive sync can truncate log files that Stata rewrites quickly

## Problem
In one stdata360 test run, `setup-offline/main` and `main-spaces` failed: the captured message log lost its end, so text checks failed. The same code passed when rerun directly in Stata, and passed in the next run in a folder outside OneDrive.

## Root Cause
The tests rewrite the same message log several times within a second (`log using ..., replace`, then read it back). OneDrive's sync client on macOS watches the folder and can put back a version of the file while Stata is still writing it.

## Solution
Put every test run folder outside any synced folder (OneDrive, Dropbox, iCloud Drive), for example `~/temp/<project>/run-NN`. Since then (runs 10 to 15), no truncated log.

## Prevention
- Default run folders of test runners to a non-synced location; never to the home folder or a synced Documents folder.
- Folders that hold virtual environments, links or git repositories also belong outside sync: sync can break links and rewrite files.
- When a test that reads back a file fails only sometimes, check where the file lives before suspecting the code.

## Related
- `.cg-docs/work-reports/2026-12-08-stdata360-setup.md`, decisions D22 and D38
- [A proxy that blocks the network also blocks net install](../testing-patterns/2026-12-09-network-blocking-proxy-also-blocks-stata-net-install.md)
