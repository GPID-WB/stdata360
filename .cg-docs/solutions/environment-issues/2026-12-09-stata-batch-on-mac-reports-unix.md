---
date: 2026-12-09
title: "Stata on a Mac can report c(os) as Unix: also test c(machine_type)"
category: "environment-issues"
language: "Stata"
tags: [stata, macos, c(os), c(machine_type), batch-mode, platform-detection]
root-cause: "Stata started from the command line (stata-mp -b) on macOS reports c(os) = \"Unix\"; only the app started from the Dock reports \"MacOSX\""
severity: "P2"
---

# Stata on a Mac can report c(os) as Unix

## Problem
`stdata360 setup` is Mac-only and refused to run (code 8368, "Mac only") in every batch test on a Mac.

## Root Cause
StataNow 19.5 started as `.../StataMP.app/Contents/MacOS/stata-mp -b do file.do` reports `c(os) = "Unix"` and `c(machine_type) = "Mac (Apple Silicon)"`. The test `c(os) == "MacOSX"` alone is false there.

## Solution
```stata
local mac = ("`c(os)'" == "MacOSX" | substr("`c(machine_type)'", 1, 3) == "Mac")
```
The setup script also checks `uname -s` = `Darwin` itself, so a wrong answer in Stata cannot run it elsewhere.

## Prevention
- Detect the platform with more than one signal, and test platform checks in the same mode users and tests run in (Dock app and batch).
- Stata batch mode always exits with status 0: judge a batch run by its log or by explicit pass markers, never by the exit status.

## Related
- `.cg-docs/work-reports/2026-12-08-stdata360-setup.md`, decision D3
