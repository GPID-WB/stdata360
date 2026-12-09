---
date: 2026-12-09
title: "Building a private Python with uv from Stata safely: own folder, chip type, copies, lock, delete only what you made"
category: "environment-issues"
language: "both"
tags: [uv, python, stata, private-python, macos, apple-silicon, rosetta, venv, rm-rf, lock]
root-cause: "A setup that deletes and rebuilds folders and calls uv with defaults can delete user files, link into a removed cache, or build a Python for the wrong chip type"
severity: "P1"
---

# Building a private Python with uv from Stata safely

## Problem
The review of `stdata360 setup` found that the first version could:
- delete a user's own `python` or `cache` folder (`rm -rf` on whatever was there, with any `STDATA360_HOME`, even relative);
- leave installed files pointing into uv's cache, which setup removes afterwards;
- build a Python for another chip type than Stata's (an Intel uv, or Stata under Rosetta), which Stata cannot load;
- let two setups write into one folder at once;
- write to `~/.cache/uv` outside its own folder.

## Root Cause
uv's defaults suit a developer's shell, not a tool that owns one folder and cleans up after itself. The script assumed the folder and its contents were its own.

## Solution (in `stdata360_setup.sh`)
- Refuse a folder name that is not a full path (`case "$home" in /*)`), and names with `"`, `$`, backtick, backslash or line breaks (checked in Stata before expansion).
- Delete only what setup made: `cache` only if it holds setup's marker file `stdata360-cache`; `python` only if it is a link, empty, or holds `pyvenv.cfg` or the ready file. Otherwise stop, step `not_ours`, delete nothing.
- One setup at a time: `mkdir "$home/setup.lock"` (atomic), removed in `finish()`.
- Every uv call: `UV_CACHE_DIR=$home/cache`, `UV_PYTHON_INSTALL_DIR=$home/pythons`, `UV_LINK_MODE=clone` (copies, so removing the cache is safe), `--no-config`, `--managed-python`.
- Ask for the chip type explicitly: `--python cpython-3.13-macos-aarch64-none` (or `x86_64`) from `uname -m`, which a child of Stata reports with Stata's own chip type. "Already set up" compares `platform.machine()` too.
- Write the ready file last; "already set up" requires it and a matching Python version, chip type, py-xcore version and install address.
- Never rebuild a Python that Stata is using: refuse when the running Python lies anywhere inside the folder.

## Prevention
- For any `rm -rf` in a setup script: prove ownership first (marker file or a known structure), and refuse relative paths.
- Make tool defaults explicit (cache, install folder, link mode, config files) when the tool runs inside someone else's program.
- Test with spaces in every path, a `HOME` that ends in `/`, a foreign folder, a held lock, and a hidden uv (installer path).

## Related
- `.cg-docs/reviews/2026-12-08-stdata360-setup-review.md`, findings 1, 5, 6, 7, 16
- `.cg-docs/work-reports/2026-12-08-stdata360-setup.md`, decisions D24 to D28
