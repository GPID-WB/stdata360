---
title: Review of stdata360 setup (feat/stdata360-setup)
date: 2026-12-08
plan: .cg-docs/plans/2026-12-08-stdata360-setup.md
work-report: .cg-docs/work-reports/2026-12-08-stdata360-setup.md
mode: full (auto-routed: install paths, rm -rf, a downloaded installer run with sh)
reviewed-commit: 3b8a0ef (plus the working tree of the time)
fix-commit: 3649e77
---

# Review: stdata360 setup and the automatic switch

Six agents covered the ten roles of a full review: adversarial; code quality;
testing; architecture with performance; documentation; reproducibility with
data quality, version control and learnings. Each finding is listed with its
outcome. "Fixed" means changed in commit `3649e77` and covered by a test that
ran in the final run (`~/temp/stdata360-setup/run-11 final`).

## P1

| # | Source | Finding | Outcome |
|---|--------|---------|---------|
| 1 | adversarial | Setup deleted `<home>/python` and `<home>/cache` without checking that it made them; `STDATA360_HOME` could be any folder, relative or `~/...` | Fixed. The folder must be a full path (refused in Stata as an unsafe name and in the script). `python` is deleted only when it is a link, empty, or holds `pyvenv.cfg` or the ready file; `cache` only when it holds setup's marker file. Otherwise 8369, step `not_ours`, nothing deleted. Unit tests `OwnFoldersTests`, `test_relative_or_tilde_folder_is_refused`; Stata `setup-offline/guards`, `unsafe-folder` |
| 2 | testing | The uv-installer branch never ran from the script that Stata writes; the copy check re-implemented Stata's reading in Python | Fixed. `setup-offline/messages` makes Stata write the script and compares it byte for byte with `stdata360_setup.sh`; new live session `setup-live/installer` hides every uv, so setup installs its own |

## P2

| # | Source | Finding | Outcome |
|---|--------|---------|---------|
| 3 | reproducibility | "Already set up" ignored the Python version | Fixed: `matches()` compares major.minor; unit test `test_other_python_version_is_rebuilt` |
| 4 | reproducibility | Library versions not pinned | Mitigated: setup.log records `uv pip list`. A lock file is out of the plan's scope (D36) |
| 5 | adversarial | With `UV_LINK_MODE=symlink` the installed files point into the cache, which setup removes after the check | Fixed: `UV_LINK_MODE=clone` for every uv call, and the cache is removed before the final check (unit tests) |
| 6 | adversarial | uv may build a Python for another chip type than Stata's (Intel uv, Rosetta Stata) | Fixed: setup asks uv for `cpython-3.13-macos-<chip>-none` from `uname -m`, and "already" compares the chip type (D26) |
| 7 | adversarial | Two setups at once; setup could delete a Python in use under another spelling | Fixed in part: a lock folder `setup.lock` (step `busy`), and setup refuses when the running Python lies anywhere in `<home>`. Not fixable here: another Stata window using the private Python (no way to see it without system tools); D28 |
| 8 | architecture | `rm -rf` of the old Python before the new one exists | Not changed (D28): the old Python is removed only when it no longer matches the package's settings, and `check` would refuse it then |
| 9 | architecture | Mata functions in the ado-file vanish after `mata clear` | Fixed: one-line Mata statements; `switch` runs the second `check` right after `mata clear` |
| 10 | code quality | After a py-xcore update the advice said "type stdata360 setup", which setup refuses in that session | Fixed: when the failing Python is the private one, the advice is restart, then setup, then check; Stata test in `setup-offline/messages` |
| 11 | documentation | Restart bullet was a fragment | Fixed |
| 12 | documentation | "Nothing is left behind" ignored a failed setup | Fixed in help and README |
| 13 | testing | `.venv` check only looked at py-xcore and was skipped if the first read failed; `-I` ignores `PYTHONDONTWRITEBYTECODE` | Fixed: `describe` uses `-B`; the runner compares every file of `.venv` (`environment/tested-venv-unchanged`) and all libraries after each case; a failed first read is a failure |
| 14 | testing | No test with spaces in `STDATA360_HOME` | Fixed: `setup-offline/main-spaces`, `switch/private-used-spaces` |
| 15 | testing | The default folder (no `STDATA360_HOME`) never ran | Fixed: `switch/default-home` with `HOME` ending in `/`; Stata now trims that slash |

## P3

| # | Source | Finding | Outcome |
|---|--------|---------|---------|
| 16 | adversarial | `uv pip list` wrote `~/.cache/uv` | Fixed: `UV_CACHE_DIR` exported for every call |
| 17 | code quality | Ready-file name set in two places | Documented as a fixed name in the settings (D32) |
| 18 | code quality | Message pointed to a log that does not exist | Fixed: "No log could be written" for steps folder, log, arguments |
| 19 | code quality | Comment on `r(path)` out of date | Fixed |
| 20 | code quality | Empty tested values made the source check pass | Fixed; unit test `test_empty_tested_values_match_nothing` |
| 21 | architecture | `r(switched)` a string; switch message in two places | Not changed (D33) |
| 22 | architecture | `STDATA360_SETUP_PATH` replaces the whole PATH | Kept; comment says it is for tests and an empty value is ignored (D34) |
| 23 | architecture | Full walk of the real `~/.local/share/stdata360` | Fixed: two levels only (D35) |
| 24 | documentation | uv's standard installer line may edit the Terminal startup file | Fixed: said in the message, help and README |
| 25 | documentation | "Writes nothing anywhere else" ignored two temporary files | Fixed |
| 26 | documentation | 8369 causes incomplete; "start with stdata360 setup" inexact | Fixed |
| 27 | testing | "Already" checks could not fail | Fixed: a marker file in the private Python must survive; the stand-in uv builds exactly once |
| 28 | testing | Branches never run: other system, no result, step messages | Fixed: `setup-offline/guards` (8368 with a stand-in `uname`, no result, failed install) |
| 29 | testing | Only `$` tested among refused characters | Fixed: `"`, backtick, backslash, line feed, carriage return, relative and `~` names, set from Python in the session |
| 30 | testing | Ready file without `bin/python` | Fixed: `switch/no-exec`; unit test with a ready file whose Python cannot answer |
| 31 | reproducibility | Commit `3b8a0ef` mixes tests, a fix and docs | Not split (D37) |
| 32 | reproducibility | Learnings worth keeping | Recommended: `/cg-compound` after merge (not run) |

## Found while fixing

- The first rerun (`run-09`, in OneDrive) failed `setup-offline/main` and
  `main-spaces`: the captured message file lost its end. The same code passed
  outside OneDrive (`run-10`). OneDrive's sync replaced a log file that Stata
  rewrote within a second. All later runs are outside OneDrive (D38).
