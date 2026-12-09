---
date: 2026-12-09
title: "Set environment settings inside one Stata session from Python, for values a do-file cannot carry"
category: "testing-patterns"
language: "both"
tags: [stata, python, os.environ, environment-variables, shell, testing, special-characters]
root-cause: "Stata has no command to set an environment variable, and a do-file cannot safely hold values with backticks, quotes or line breaks"
severity: "P3"
---

# Set environment settings inside one Stata session from Python

## Problem
stdata360 tests had to give `STDATA360_HOME` values with a backtick, a double quote, a backslash, a line feed or a carriage return, and had to change settings such as `STDATA360_SETUP_PATH` between steps of one session. Stata has no `setenv`, and such characters cannot be written into a do-file line without Stata reading them as its own syntax.

## Root Cause
Stata reads environment settings with `: environment NAME` and passes its environment to `shell`. Only the process that starts Stata (the test runner) sets them, once, unless something inside the session changes the process environment.

## Solution
A one-line `python:` statement changes the environment of Stata's own process. A probe proved that both `: environment` and children started by `shell` see the new value:

```stata
python: import os; os.environ["STDATA360_HOME"] = "/tmp/run/home" + chr(96) + "x"
local home : environment STDATA360_HOME
shell /bin/sh -c 'printf "%s" "$STDATA360_HOME" > seen.txt'
```

Build awkward characters with `chr()` in Python, never in the do-file text.

## Prevention
- Inside `if {}` blocks, use one-line `python:` statements; a multi-line `python:` block inside a Stata block fails.
- Use this only in tests. Production code should read settings, not set them.
- Python must already be the session's chosen Python; starting Python fixes the interpreter for the rest of the session.

## Related
- `.cg-docs/work-reports/2026-12-08-stdata360-setup.md`, decision D39
- `tests/pilot_setup.do`, scenario `unsafe_folder`
