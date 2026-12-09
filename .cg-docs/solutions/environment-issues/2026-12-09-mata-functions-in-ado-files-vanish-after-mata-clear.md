---
date: 2026-12-09
title: "Mata functions defined in an ado-file vanish after mata clear: use one-line Mata statements"
category: "environment-issues"
language: "Stata"
tags: [stata, mata, ado-file, mata-clear, r3499, robustness]
root-cause: "Mata functions compiled when an ado-file loads live in Mata's memory; mata clear removes them, but the ado program stays loaded and is not reloaded"
severity: "P2"
---

# Mata functions defined in an ado-file vanish after mata clear

## Problem
`stdata360 check` stopped with `r(3499)` (function not found) after a user typed `mata clear` in the same session. The review found it; a test confirmed it.

## Root Cause
The ado-file defined helper Mata functions in a `mata:` block. They are compiled into Mata's memory when the ado-file is first loaded. `mata clear` removes them, but Stata keeps the ado program in memory, so the program is not reloaded and the functions are not compiled again.

## Solution
Replace the functions with one-line `mata:` statements that read and write locals directly, so nothing has to persist in Mata's memory:

```stata
mata: st_local("home", ustrregexra(st_local("home"), "(?<=.)/+\z", ""))
mata: st_local("unsafe", strofreal(st_local("home") != "" & substr(st_local("home"), 1, 1) != "/"))
```

Test it: run `mata: mata clear`, then the command again, in one session.

## Prevention
- In ado-files, avoid Mata functions unless they ship in a compiled `.mlib`, which Stata finds again after `mata clear`.
- `st_local()` in a one-line statement is often enough for string checks, and it never expands the value as Stata syntax (safe for names with quotes or backticks).

## Related
- `.cg-docs/work-reports/2026-12-08-stdata360-setup.md`, decision D29
- `.cg-docs/reviews/2026-12-08-stdata360-setup-review.md`, finding 9
