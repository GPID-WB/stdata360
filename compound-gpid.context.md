# Project Context

Additional context for Kilo and Compound GPID. This file is shared with the team.

## Data Sources
<!-- Where does data come from? File paths, databases, APIs, vintage conventions -->

## Domain Rules
<!-- Project-specific rules that Kilo should always follow -->
- Only py-xcore contacts Data360. stdata360 uses the dataset's own names, codes and column definitions.
- In pilot version 0.7.0, `check`, `datasets`, `choose`, `describe` and `get` run py-xcore as a separate program. They use the private Python when setup has completed it. Otherwise they use the Python that Stata is set to. They leave Stata's own Python and its settings alone.
- Installation copies four files: the command, the help file, the separate Python program and the dialog box. The setup script is included in the command.
- `datasets` lists the datasets for an agency. `describe` lists a dataset's columns or the codes for one column. Both show the list in Results. With `frame()`, Stata also copies the full table, including codes beyond the 300 shown, into a new frame. Codes stay text. Availability that Data360 does not report is stored as missing. A confirmed absence of data is stored as zero.
- A dataset link opens `choose`, which shows codes and row counts for the current choices. `db stdata360` offers the same choices. Only Download starts a download from either screen. Above 200,000 rows, the printed command still works.
- `describe` shows which columns `filters()` accepts. The column needs an official code list, whatever its role. Use `start()` and `end()` for `TIME_PERIOD`. The `describe` links open listings.
- `get` copies the returned rows and columns into a new frame in the same order and with the same column names. It keeps number columns and converts measures with safe numbers and yearly `TIME_PERIOD`. Codes stay text. Blanks become Stata missing values in number columns and empty strings in text columns. If an entry prevents converting a measure, the column stays text and the command reports it.
- Tested combination: Python 3.13.13, or Python 3.13.14 installed by setup with uv 0.12.0, and py-xcore 0.9.0 from the release zip (commit `0c43e68`) with the library versions in its release's `constraints.txt`. The supported Python range is 3.11 to 3.14.
- After an update on a Mac, run `stdata360 setup` once to prepare the files for faster starts. After `stdata360 setup` succeeds, type `stdata360 check` in the same session. Commands in messages use SMCL, Stata's display codes. Use `{stata ...}` for clickable commands and `{cmd:...}` for plain command display.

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
