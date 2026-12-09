---
date: 2026-12-09
title: "net install does not copy .sh files: ship a shell script inside the ado-file and test the copy byte for byte"
category: "build-errors"
language: "Stata"
tags: [stata, net-install, ado-file, shell-script, file-write, compound-quotes, packaging]
root-cause: "net install does not copy .sh files, so a script listed in the package manifest never reaches the user"
severity: "P2"
---

# Ship a shell script inside a Stata ado-file

## Problem
`stdata360 setup` runs a POSIX shell script. `net install` does not install `.sh` files, so the script cannot travel as its own file.

## Root Cause
`net install` does not copy `.sh` files into Stata's folders, so a script listed in the package never reaches the user's computer.

## Solution
- Keep the reference copy `stdata360_setup.sh` in the repository, not installed.
- The ado-file holds a program, `stdata360_setup_script`, that writes the script line by line to a temporary file, one `file write` per line inside compound quotes:
  ```stata
  file write `fh' `"#!/bin/sh"' _n
  ```
- Rules for the script text so Stata does not read it as its own syntax: no backtick character; no double quote followed by an apostrophe (`"'`); every `$` written as `\$` in the ado copy.
- `tests/setup_script_copy.py --update` regenerates the ado copy from the reference; without `--update` it checks that they agree.
- The real proof is in Stata: a test session installs the package, makes Stata write the script, and compares `fileread()` of that file with `fileread()` of `stdata360_setup.sh`. A check that re-implements Stata's reading in Python can agree with itself and still miss how Stata really writes the file (review finding 2).
- Run it with `shell /bin/sh "<script>" ...`. `shell` returns no exit status, so the script always exits 0 and writes its result to a status file (key=value lines, written to `.tmp` and renamed).

## Prevention
- Generate the embedded copy from the reference, never edit it by hand.
- Test the copy that users run (written by Stata after `net install`), not a re-implementation.

## Related
- `.cg-docs/work-reports/2026-12-08-stdata360-setup.md`, decision D6
- `.cg-docs/reviews/2026-12-08-stdata360-setup-review.md`, finding 2
