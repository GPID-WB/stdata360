# Project Context

Additional context for Kilo and Compound GPID. This file is shared with the team.

## Data Sources
<!-- Where does data come from? File paths, databases, APIs, vintage conventions -->

## Domain Rules
<!-- Project-specific rules that Kilo should always follow -->
- Only py-xcore contacts Data360; stdata360 passes values through and holds no Data360 rule.
- stdata360 never changes the user's permanent Python setting (never `python set exec ..., permanently`); it switches to its private Python for the session only.
- Tested combination (v0.3.0): Python 3.13.13 with py-xcore 0.9.0 from the release zip (commit `0c43e68`) and the library versions in its release's `constraints.txt`. The supported Python range is 3.11 to 3.14.
- After `stdata360 setup`, messages always say: restart Stata, then `stdata360 check`. Commands in messages use SMCL: `{stata ...}` when they work right away, `{cmd:...}` otherwise.

## Work in Progress
<!-- Modules, features, or migrations currently underway -->

## Workspace Notes
<!-- Related folders, dependencies on other projects in the VS Code workspace -->
- py-xcore (the Python library stdata360 calls) is developed separately: github.com/tonyfujs/py-xcore.
- Stata batch: `/Applications/StataNow/StataMP.app/Contents/MacOS/stata-mp -b do <file>`; exit status is always 0, so judge runs by logs or pass markers.
- Test run folders go outside OneDrive (sync truncated logs once).
- No CI yet: before each merge, `tests/run_pilot_checks.py --case all --live` installed from the GitHub raw address of the exact head commit counts as the check; post it as commit status `local/pilot-checks`. Closing records go in the PR before that run.

## Wiki Configuration
<!-- folder: wiki -->
<!-- audience: developers | researchers | end-users -->
<!-- tone: technical | conversational | formal -->
