---
date: 2026-12-23
title: "Step 2: run py-xcore as a separate program, outside Stata"
status: completed
completed-phases: [1, 2]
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

Added after the independent review of this plan, and approved by Andres (23 Dec 2026):

9. **Tables that cannot be a useful frame** are refused with 8367: a table with rows but no columns, and more columns than the file format holds (32,767). Version 0.3.0 made a frame with rows and no variables in the first case. Data360 is not expected to send either.

## Rules between the files

Both sides follow these rules. The code and the tests use them as they are.

**Start.** The launcher script takes: Python, handoff file, mode (`check` or `get`), request, result, message, data, log. It unsets `__PYVENV_LAUNCHER__` and `PYTHONEXECUTABLE`, which on a Mac redirect Python even with `-E` (added after the code review), and runs `exec "$1" -E -P -B -X utf8 "$2" "$3" "$4" "$5" "$6" "$7"` with all output in the log. The handoff file has `main(argv)`, where `argv` is the five values from mode to data, and calls it only when it is run as a program.

**Who owns the files.** Stata deletes a temporary file when the program that made it ends, and a called program does not see its caller's locals. So `check` and `get` each make their own temporary names, write their own request and read their own result. They pass only paths to `stdata360_run`. Every path is new for each command, so an old result cannot be read as a new one.

**Request.** UTF-8; each name and each value ends with a zero byte. Names, in this order: `tested_python`, `tested_pyxcore_version`, `tested_pyxcore_commit`, `tested_pyxcore_archive`; for `get` also `endpoint`, `agency`, `dataflow`, `key`, `start`. Any other content is an error.

**Version of the handoff file.** Before the start, Stata reads the file and looks for the line `HANDOFF_VERSION = "<version>"`. Missing file, unreadable file or another version: 8363. This is needed because the 0.3.0 file, run as a program, does nothing and says nothing.

**Result.** UTF-8 lines `key=value`, split at the first `=`. Keys: `status` (`ok` or `error`), `failure`, `python_version`, `pyxcore_version`, `pyxcore_commit`, `pyxcore_url`, `warning`, `note`; after a good `get` also `table_rows`, `table_columns` and `name_1`, `width_1`, `name_2`, ... Line breaks in a value become spaces. The program closes the data and message files first, then writes the result under another name in the same folder, and renames it as its last act. It removes that other file if it fails. Stata reads the data only after `status=ok`. No file, no valid `status`, or a failure name that stdata360 does not know: 8373.

**Names and text in the data file.** The program builds a new table from the checked Python values, every column `dtype=object`, with the neutral names `v1`, `v2`, ... Stata renames them to the checked names. Two facts make this necessary: pandas writes a column of categories as numbers without a warning, and it changes names that Stata accepts, such as `class`, `NULL` and `_se`.

**Messages.** Text from outside (py-xcore's words, the log's last five lines) is escaped once with the brace rule of `stata_text()` and printed line by line with Mata's `errprintf("%s\n", ...)`. It is never pasted into a Stata command: a double quote followed by an apostrophe breaks `display`, even with `macval()`.

**Codes for a failed copy.** 8367 when the program reports that it cannot write the data file, or when `append`, a rename or a count fails in Stata. 8373 when there is no result to trust. The 8373 message starts: "stdata360: the separate Python program did not return a usable result."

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
- **Files**: `stdata360_handoff.py`, `tests/test_stdata360_handoff.py`, the version line of `stdata360.sthlp` and `stdata360.pkg`
- **Details**:
  - Called as the section "Rules between the files" says, with `main(argv)`.
  - `check`: read and assess py-xcore. `get`: the same assessment first, then download, check the table, write `<data>`.
  - Keep `download_failure()`, `download()`, `make_client()`, `read_table()`, `assess_setup()` and `read_pyxcore_install()`. `check_table()` gets the plain name rule (decision 7).
  - Replace `copy_table()` with a function that writes the `.dta` with pandas (version 118) from the checked values, as the rules say. Any pandas warning is a failure. Keep every check of today before writing: pandas changes missing values and zero bytes in silence.
  - Remove every use of `sfi`. Raise the version to 0.4.0 in all four places (ado-file, handoff, help file, `stdata360.pkg`).
- **Test Scenarios**: a good table; a column of categories; the names `class`, `NULL` and `_se`; no columns; empty cells and 2,045 bytes; each planned failure; a request file cut short; a result path that cannot be written.
- **Tests**: `.venv/bin/python -B -m unittest tests.test_stdata360_handoff`
- **Acceptance criteria**: `grep sfi stdata360_handoff.py` finds nothing. The Python tests also compare the ado-file with the handoff, so they pass only when steps 1 to 3 are done together.

### 2. Start the program from Stata

- **Requirements**: R1, R2, R3, R6, R7
- **Files**: `stdata360.ado`, `stdata360.pkg`
- **Details**:
  - One new program, `stdata360_run`, used by `check` and `get`: choose the Python (decision 2), check its version range when it is not the private one, find `stdata360_handoff.py` on the ado-path, expand a leading `~`, check the handoff version, start the program. The caller writes the request and reads the result (rules above).
  - The start: a temporary `/bin/sh` script that runs `exec "$1" -E -P -B -X utf8 ...` and sends all output to a temporary log. The shell line holds only paths. Refuse a path with a double quote, `$`, a backtick, a backslash or a line break, as setup does. On Windows, a direct line (decision 8) that allows backslashes.
  - The request is written with one-line Mata statements that leave no Mata names behind, and no Mata functions (they vanish after `mata clear`). File handles are closed on every way out.
  - The supported range is checked before the start for a Python that Stata is set to. For the private Python, setup fixes the version.
- **Test Scenarios**: Python not started; another Python started; no Python in Stata at all; ado folder with a space, an apostrophe or `~`; Python that crashes at once.
- **Tests**: step 4
- **Acceptance criteria**: no `python:` line and no `python set exec` command is left in the package's code. Only `python query`, and message text that shows a command, remain.

### 3. Move `check`, `get` and the messages to it

- **Requirements**: R1, R2, R3, R4, R5, R7
- **Files**: `stdata360.ado`
- **Details**:
  - `check`: same report; drop `r(switched)`.
  - `get`: same checks before any download; one program start for the setup check and the download together. Then `append` the file into the temporary frame, compare the counts, check that every column is fixed-width text, rename the columns, and give columns narrower than 9 the format `%9s`, as today.
  - The frame gets its final name as the last act. That rename and the returned results are protected from Break (`nobreak`); before them, Break leaves nothing behind and gives code 1.
  - Messages: remove "restart Stata" where it is no longer true, in `stdata360_guidance` and at the end of setup. Setup keeps 8370 as in decision 4. A failed private Python is rebuilt with `stdata360 setup`, with no restart, except when Stata itself is running that Python: then setup still stops with 8370 and asks for a restart. A restart is also still needed to change the Python of Stata by hand after it has started.
- **Test Scenarios**: Kenya; an existing frame; each failure code; data in memory unchanged and still marked as before.
- **Tests**: step 4
- **Acceptance criteria**: R3 to R5 hold in the tests of step 4.

## Phase 2: Tests, documents and proof

### 4. Move the Stata tests to the new way

- **Requirements**: R1, R2, R3, R4, R5, R6, R7
- **Files**: `tests/pilot_*.do`, `tests/pilot_stubs.py`, `tests/run_pilot_checks.py`, one new file `tests/pilot_child.py`
- **Details**:
  - Today the tests replace the py-xcore client inside Stata's Python. New way: the stand-in private Python starts the real `stdata360_handoff.py` with a stand-in client, and records the calls in a file. The package itself gets no test switch.
  - The offline guards move with the work: they sit in the stand-in program and are set before py-xcore is loaded, they stop any outside connection, and one test proves that they do. Each session must leave a fresh record of its calls, also after an error.
  - Tests that start Stata's own Python keep the plain links to the tested Python.
  - Every scenario of today keeps a test, or the report says why it no longer applies.
  - Rename the case `switch` to `sessions`: Python not started; another Python started; no Python; half-built private Python; Python by hand; settings unchanged.
  - New case `hosted`: Stata started inside another Python with `pystata`, with wrong `PYTHONHOME` and `PYTHONPATH`. `check` and `get` must work.
  - New scenarios: 8373; frame with no file name and marked as not saved; no Mata names left behind; `~` in the ado-path; a real 0.3.0 handoff file next to the new ado-file (8363); a damaged data file (8367); a table of categories; the names `class` and `_se`.
  - `hosted` must not let the runner choose Stata's Python first. With version 0.3.0 it must fail with 8370, not with another error.
- **Test Scenarios**: as listed.
- **Tests**: `tests/run_pilot_checks.py --case all`. The `install` case also reads the help file, so it passes only after step 5.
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

- [x] README and help file: behaviour, codes, results, limits, update note
- [x] Comments at the top of `stdata360.ado` and `stdata360_handoff.py`
- [x] Version 0.4.0 in its four places
- [x] `compound-gpid.md` current focus; roadmap; execution report

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| Wrong or changed cells without any error | The data file is built from checked text only; Stata checks that every column is text; compare every cell in the tests and with the live reference; check counts before the frame gets its name |
| The new tests check less than the old ones | A list that matches each old scenario to its new test; deliberate errors must be caught |
| `get` is slower: about 2.7 seconds against 1.3 in the first trial | One program start for each command; report the measured time |
| Windows start line is wrong | Marked as not run in the documents; tested in step 5, before colleagues get it |
| Someone's do-file uses `r(switched)` or `r(restart_needed)` | Pilot with few users; the update note says so |
| The user presses Break during a download | The frame gets its name as the last act; Andres tries it once in the Stata window |
| A Python set up by hand finds py-xcore only through `PYTHONPATH` | It stops with 8364 and the usual advice; the documents say so in one line |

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
