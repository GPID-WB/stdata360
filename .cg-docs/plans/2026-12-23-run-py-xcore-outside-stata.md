---
date: 2026-12-23
title: "Step 2: run py-xcore as a separate program, outside Stata"
status: active
scope: "Standard"
brainstorm: null
language: "both"
estimated-effort: "medium"
deviation-policy: "ask"
artifact-schema-version: 1
phases: 2
tags: [stata, python, py-xcore, separate-program, stata-mcp]
---

# Plan: Step 2: run py-xcore as a separate program, outside Stata

## Objective

`stdata360 check` and `stdata360 get` run py-xcore as its own program, with stdata360's private Python, and Stata opens the data file it leaves. They work in any Stata session, also when Python has already started there. ClickUp 1gar0bkq2jh; version 0.4.0.

## Context

**Root cause.** A Stata session holds one Python and cannot change it after it starts. stdata360 loads py-xcore inside that Python, so another program that starts Python first (the Stata MCP, or the user) blocks it: code 8370. Restarting Stata does not help in the MCP, because the MCP itself starts Python. A better message would only treat the symptom. Leaving Stata's Python out of the work removes the cause.

**What happens today.** `check` switches Stata to the private Python, loads `stdata360_handoff.py` inside Stata and reads the installed versions. `get` runs `check` quietly, then `get_table()` downloads and copies cell by cell with Stata's Python tools (`sfi`).

**Probes on 23 Dec 2026** (Mac, StataNow 19.5, private Python 3.13.14; files in `~/temp/stdata360-step2/probes`):

| Question | Result | Consequence |
|---|---|---|
| Does it work when Stata lives inside another Python? | Yes. In a Stata started by Python 3.15 (`pystata`, as the MCP does), `stdata360 check` stops with 8370 and the separate program works. | This can be an automatic test, without VS Code. |
| Can the host's Python settings break the private Python? | Not with `-E`: the program ran although `PYTHONHOME` and `PYTHONPATH` pointed to folders that do not exist. | Start Python with `-E -P -B -X utf8`. |
| `use` or `append` to open the file? | `use` leaves the frame tied to the temporary file and marked as saved. `append` into the empty frame leaves no file name and marks it as not saved. | Use `append`. |
| Does text arrive exactly? | The probe's lengths were right for line breaks, quotes, macro characters, spaces at the ends, accents, empty cells and 2,045 bytes. One value was compared byte for byte. | Tests compare every cell. |
| Do option values reach the program exactly? | Yes, in a file with a zero byte after each value: a value with a backtick, quotes, `$`, a backslash and a line break, and one of 5,000 bytes. | No value ever goes on the command line. |
| Does Stata give a usable path for `stdata360_handoff.py`? | Not always: `findfile` can return `~/...`, which the shell does not expand inside quotes. | Expand `~` before the call. |
| Does the user's own shell matter? | It also worked with `SHELL=/bin/tcsh`. | Start through a small `/bin/sh` script, as setup does. |
| Time | About 1.1 seconds to start Python, load the libraries and write a small file. | One program start for each command, not two. |

## Decisions in this plan

1. **One way only.** All of `check` and `get` moves out. The code inside Stata's Python is removed, not kept as a second way.
2. **Which Python.** The private one when setup has completed it. Otherwise the one Stata is set to (`python query` tells its path and version without starting it). So a Python set up by hand still works.
3. **No more switching.** stdata360 stops running `python set exec`. The line "Using stdata360's private Python for this session" and the results `r(switched)` and `r(restart_needed)` go away. After setup or a new install, no restart is needed.
4. **Code 8370** goes away for `check` and `get`. It stays only for `setup`, when the user has set Stata itself to the private Python and it is running: setup must not rebuild a Python in use.
5. **New code 8373, `program_failed`:** the separate program ended without a result. The message shows the last lines the program wrote. Today such a defect gives Stata's code 7102.
6. **The data file** is a Stata file (`.dta`) in Stata's temporary folder, deleted by Stata. It can also carry numbers and missing values, which step 3 needs.
7. **Same data rule as today:** complete text columns only. One small difference: column names may use only plain letters, digits and `_`, at most 32 characters. Today Stata judges the name and also accepts accented letters.
8. **Windows** gets its own start line, written but not run, and the documents say so, as they do today. Step 5 tests it.

## Requirements

| ID | Requirement | Source |
|----|-------------|--------|
| R1 | `check` and `get` work in the Stata window, in batch mode and through the Stata MCP, whether or not Python has started | ClickUp 1gar0bkq2jh |
| R2 | They never start or change Stata's own Python | Decisions 1 and 3 |
| R3 | A failure leaves no frame, and data, frames and settings unchanged | ClickUp; today's rule |
| R4 | Codes 8361 to 8367, 8371 and 8372 keep their meaning; 8370 is for setup only; 8373 is new | Decisions 4 and 5 |
| R5 | The data equal today's, cell by cell, and the new frame has no file name and is marked as not saved | Probe |
| R6 | Option values reach py-xcore unchanged, and no Stata macro or shell text in them runs | Today's rule |
| R7 | A Python set up by hand still works | Decision 2 |
| R8 | The help file and README describe the new behaviour | Project practice |

## Phase 1: The separate program

### 1. Make `stdata360_handoff.py` a program

- **Requirements**: R3, R4, R5, R6
- **Files**: `stdata360_handoff.py`, `tests/test_stdata360_handoff.py`
- **Details**:
  - Called as `stdata360_handoff.py check|get <request> <result> <message> <data>`.
  - `<request>`: UTF-8 name and value pairs, each ended by a zero byte. It holds the expected version, the tested versions and, for `get`, the endpoint and the four query values.
  - `<result>`: `key=value` lines, one line per value, written to a second name and renamed as the last act. No result file means the program failed. A planned failure is a result, with its name in `failure`.
  - `<message>`: the error lines to show, already escaped with `stata_text()`.
  - `check`: compare the versions, then read and assess py-xcore. `get`: the same assessment first, then download, check the table, write `<data>`.
  - Keep `download_failure()`, `download()`, `make_client()`, `read_table()`, `assess_setup()` and `read_pyxcore_install()`. `check_table()` gets the plain name rule (decision 7).
  - Replace `copy_table()` with a function that writes the `.dta` with pandas (version 118), text columns only, no row labels. Turn a pandas warning into a failure, so that no renaming passes in silence.
  - Remove every use of `sfi`. Raise the version to 0.4.0.
- **Test Scenarios**: a good table; empty cells and 2,045 bytes; each planned failure; a request file cut short; a result path that cannot be written.
- **Tests**: `.venv/bin/python -B -m unittest tests.test_stdata360_handoff`
- **Acceptance criteria**: the tests pass, and `grep sfi stdata360_handoff.py` finds nothing.

### 2. Start the program from Stata

- **Requirements**: R1, R2, R3, R6, R7
- **Files**: `stdata360.ado`, `stdata360.pkg`
- **Details**:
  - One new program, `stdata360_run`, used by `check` and `get`: choose the Python (decision 2), check its version range when it is not the private one, find `stdata360_handoff.py` on the ado-path, expand `~`, write the request, start the program, read the result.
  - The start: a temporary `/bin/sh` script that runs `exec "$1" -E -P -B -X utf8 ...` and sends all output to a temporary log. The shell line holds only paths. Refuse a path with a double quote, `$`, a backtick, a backslash or a line break, as setup does. On Windows, a direct line (decision 8) that allows backslashes.
  - The request is written with one-line Mata statements that leave no Mata names behind, and no Mata functions (they vanish after `mata clear`).
  - No result file: 8373, with the last lines of the log.
- **Test Scenarios**: Python not started; another Python started; no Python in Stata at all; ado folder with a space, an apostrophe or `~`; Python that crashes at once.
- **Tests**: step 4
- **Acceptance criteria**: no `python:` line and no `python set exec` command is left in the package's code. Only `python query`, and message text that shows a command, remain.

### 3. Move `check`, `get` and the messages to it

- **Requirements**: R1, R2, R3, R4, R5, R7
- **Files**: `stdata360.ado`
- **Details**:
  - `check`: same report; drop `r(switched)`.
  - `get`: same checks before any download; one program start for the setup check and the download together. Then `append` the file into the temporary frame, compare the counts with the result, and rename the frame.
  - Messages: remove "restart Stata" where it is no longer true, in `stdata360_guidance` and at the end of setup. Setup keeps 8370 as in decision 4. A failed private Python is rebuilt with `stdata360 setup`, with no restart.
- **Test Scenarios**: Kenya; an existing frame; each failure code; data in memory unchanged and still marked as before.
- **Tests**: step 4
- **Acceptance criteria**: R3 to R5 hold in the tests of step 4.

## Phase 2: Tests, documents and proof

### 4. Move the Stata tests to the new way

- **Requirements**: R1, R2, R3, R4, R5, R6, R7
- **Files**: `tests/pilot_*.do`, `tests/pilot_stubs.py`, `tests/run_pilot_checks.py`, one new file `tests/pilot_child.py`
- **Details**:
  - Today the tests replace the py-xcore client inside Stata's Python. New way: the stand-in private Python starts the real `stdata360_handoff.py` with a stand-in client, and records the calls in a file. The package itself gets no test switch.
  - Every scenario of today keeps a test, or the report says why it no longer applies.
  - Rename the case `switch` to `sessions`: Python not started; another Python started; no Python; half-built private Python; Python by hand; settings unchanged.
  - New case `hosted`: Stata started inside another Python with `pystata`, with wrong `PYTHONHOME` and `PYTHONPATH`. `check` and `get` must work.
  - New scenarios: 8373; frame with no file name and marked as not saved; no Mata names left behind; `~` in the ado-path.
- **Test Scenarios**: as listed.
- **Tests**: `tests/run_pilot_checks.py --case all`
- **Acceptance criteria**: all cases pass, and the `hosted` case fails with version 0.3.0.

### 5. Documents

- **Requirements**: R8
- **Files**: `README.md`, `stdata360.sthlp`, `compound-gpid.md`
- **Details**: how it works now; codes 8370 and 8373; removed results; fewer restarts; Stata MCP; what is still not verified; updating from 0.3.0. Update the current focus in `compound-gpid.md`.
- **Test Scenarios**: every code and every `r()` result in the ado-file appears in the help file, and none that is gone.
- **Tests**: version test in `tests/test_stdata360_handoff.py`; a search for "switch" and "restart".
- **Acceptance criteria**: no sentence describes the old behaviour, except in the update note.

### 6. Review and full check

- **Requirements**: R1, R2, R3, R4, R5, R6, R7, R8
- **Files**: none, except fixes; closing records in `.cg-docs/` before the final check
- **Details**: an independent review of the change; deliberate errors put into a copy to see that the tests catch them; the full run on the exact pull request commit, installed from GitHub; the result as a commit status and a comment.
- **Tests**: as in step 1 of the roadmap (`.dispatch/step1/run_suite.sh`, adapted)
- **Acceptance criteria**: the verification surface below, then Andres's test. No merge before Andres says so.

## Testing Strategy

Plain Python tests for each function; Stata tests in batch mode with a stand-in client, and no network; the same in a Stata hosted by another Python; one live download compared with a reference saved minutes before; one live setup. Tests never touch `~/.local/share/stdata360` or the permanent Python setting.

## Documentation Checklist

- [ ] README and help file: behaviour, codes, results, limits, update note
- [ ] Comments at the top of `stdata360.ado` and `stdata360_handoff.py`
- [ ] Version 0.4.0 in its four places
- [ ] `compound-gpid.md` current focus; roadmap; execution report

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| Wrong or changed cells without any error | Compare every cell in the tests and with the live reference; check counts before the frame gets its name; treat pandas warnings as failures |
| The new tests check less than the old ones | A list that matches each old scenario to its new test; deliberate errors must be caught |
| `get` is slower: about 2.7 seconds against 1.3 in the first trial | One program start for each command; report the measured time |
| Windows start line is wrong | Marked as not run in the documents; tested in step 5, before colleagues get it |
| Someone's do-file uses `r(switched)` or `r(restart_needed)` | Pilot with few users; the update note says so |
| The user presses Break during a download | No frame exists before the program ends; Andres tries it once in the Stata window |

## Out of Scope

- Numbers as numbers, choosing data by name, default frame names (step 3)
- Listing datasets (step 4)
- Testing on Windows, and setup on Windows (step 5)
- Progress messages and large downloads

## Completion Contract

### Outcome

`stdata360 check` and `stdata360 get` give the same data and codes as version 0.3.0 in any Stata session on a Mac, also in the Stata MCP, and never touch Stata's own Python.

### Verification Surface

| ID | Evidence Required | Command/Artifact | Required |
|----|-------------------|------------------|----------|
| V1 | Python tests pass | `unittest` on the three test files | yes |
| V2 | All offline Stata cases pass, `hosted` and `sessions` included | `run_pilot_checks.py` | yes |
| V3 | The `hosted` case fails with version 0.3.0 | run against `main` | yes |
| V4 | Live Kenya download equals the reference; live setup passes | cases `get-live`, `setup-live` | yes |
| V5 | Deliberate errors are caught | list in the execution report | yes |
| V6 | Independent review has no open finding | review report | yes |
| V7 | V1, V2 and V4 on the exact pull request commit, installed from GitHub | commit status and comment | yes |
| V8 | Andres's test: Stata from the Dock, and the Stata MCP | Andres's message, recorded on the pull request | yes |

### Constraints

| ID | Constraint | Check |
|----|------------|-------|
| C1 | Only py-xcore contacts Data360 | review |
| C2 | Stata's Python is never started or changed, for the session or permanently | `sessions` case |
| C3 | No test switch in the package files | review |
| C4 | Tests leave `~/.local/share/stdata360` unchanged | runner's own check |
| C5 | Works with Stata 16 commands (`version 16`) | review; not run on Stata 16 |

### Boundaries

- Allowed: the package files, `tests/`, `README.md`, `compound-gpid.md`, `.cg-docs/`, `roadmap.json`
- Out of scope: everything listed under Out of Scope; py-xcore itself

### Iteration Policy

1. A failed check: find the cause, fix it there, run the check again.
2. A finding that shows a decision above is wrong: stop and show Andres the evidence.
3. Any new commit after the final check needs a new full run.

### Blocked-Stop Conditions

- The data differ from the reference and the cause is not in stdata360
- The program cannot be started from the Stata window or the MCP, although the `hosted` case passes
- A change to py-xcore would be needed
