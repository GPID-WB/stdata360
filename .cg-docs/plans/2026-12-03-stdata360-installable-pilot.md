---
date: 2026-12-03
title: "First installable stdata360 pilot: install, help, check, and one Kenya download"
status: completed
completed-date: 2026-12-03
scope: "Standard"
brainstorm: null
language: "both"
estimated-effort: "medium"
deviation-policy: "ask"
artifact-schema-version: 1
execution-report: .cg-docs/work-reports/2026-12-03-stdata360-installable-pilot.md
completed-phases: [1, 2]
phases: 2  # convenience hint -- may be stale; always recount from ## Phase headers
tags: [stata, python, data360, package, net-install, frames, pilot]
---

# Plan: First installable stdata360 pilot

## Objective

Give a teammate a Stata package they can install with `net install` and use for one real task: check their setup with `stdata360 check`, read `help stdata360`, and download the Kenya population series into a new named frame (a separate table in Stata memory) with `stdata360 get`.

The pilot uses the tested `py-xcore` version and the Data360 test service. It is not a public release.

## Context

**What is already proven.** The completed plan `.cg-docs/plans/2026-12-01-verify-stata-python-data360.md` is evidence, not a design. It showed that Stata can call `py-xcore`, receive the Kenya series, and match a separate Python run for all 36 rows (2015-2050). It also showed that a library failure can be caught without touching the data in memory. Its three reviews are closed. Their lessons shape the checks in this plan:

- A check must fail for the right reason. A generic Python error code is not enough; each planned failure needs its own code.
- Compare values before Stata rounds them.
- Compare the request that was recorded with the request that was actually sent.
- Tie a reference to its request, its Python environment, its time, and a checksum of its contents.

**What does not exist yet.** There is no Stata command, help file, or install file. The repository holds only tests (`tests/`) and setup instructions (`README.md`).

**Tested versions as of this plan.**

| Part | Tested | Source of the evidence |
|------|--------|------------------------|
| Stata | StataNow 19.5 MP (build of 3 June 2026), macOS on Apple Silicon. The earlier reports say "native Stata" and do not record the version. This is the only Stata on the test machine, so it is the version that ran. Step 1 records it explicitly. | Probes on 2026-12-03 |
| Python | 3.13.13, in a `uv` environment | Work report, 2026-12-01; probes on 2026-12-03 |
| py-xcore | 0.6.0, installed from `github.com/tonyfujs/py-xcore` at commit `02d7589659aec550492b39661c94b267f1db6f85` | `README.md`, installed package record |
| Its dependencies in that run | pandas 3.1.2, pysdmx 1.23.0, httpx 0.29.0, pyarrow 25.0.1, numpy 2.5.5 | Installed environment |
| Service | Data360 test service, `https://idpms-qa.worldbank.org/disseminate/sdmx` | Work report and reviews |

**Not verified.**

- Stata 16, 17, 18, and Stata 19 without the StataNow updates. Stata 16 is the declared minimum because frames and Python support start there, but nothing older than 19.5 has run.
- Stata editions other than MP.
- Windows and Linux. The Windows commands in `README.md` were read, not run. The way to produce "Stata finds no Python" (fact 6 below) is known only for macOS.
- Python 3.11, 3.12 and 3.14. The library says it supports 3.11 to 3.14; only 3.13 has run. These versions stay unverified in this pilot.
- Python from Anaconda or the operating system. Only a `uv` environment has run.
- The production Data360 service, any other dataset, and any other time frequency.
- `help stdata360` in the Stata window. Batch Stata cannot test it (fact 8), so it stays unverified until a person looks once (V11).
- What happens when the user presses Break during a download.

**Facts checked on 2026-12-03 with throwaway probes.** Two separate sets of probes ran, one during planning and one during an independent plan review. Nothing was kept.

1. `net install` from a local folder, including a path with spaces, installs a `.py` file listed in the package manifest (the `.pkg` file that tells Stata which files to install). Stata puts the command and help file in a folder named after their first letter (`PLUS/s/` for this package) and the Python file in `PLUS/py/`. `python: import` finds it with no extra setting, **but only if Python started after that folder existed**. If Python started first, the import fails until Python's file cache is refreshed (`importlib.invalidate_caches()`).
2. **Stata and Python both look in the current folder first.** In a session started in the folder that holds the package source, `which`, `findfile` and `python: import` all returned the source copies, not the installed ones, even after `ado uninstall`. A test that starts in the repository root therefore tests the working copy and cannot prove an install.
3. A frame created under a temporary name and then renamed is kept after the program ends. If the program stops with an error before the rename, the temporary frame is gone, the requested frame does not exist, and the data signature and current frame are unchanged. This holds for a Python error part-way through the copy and for a Stata error after the copy.
4. `confirm new frame <name>` returns code 110 when the frame exists. An invalid frame name gives 198.
5. Stata in batch mode (run from the command line without windows) returns success to the shell even when a do-file fails. Tests need their own pass marker. The batch log is named after the last word on the command line, not always after the do-file. Every batch session also runs the user's own `profile.do`.
6. When Stata finds no Python at all, `python query`, `python search` and `python:` all return code 111. This state can be produced for one batch process by starting it with an emptied `PATH`, which changes no setting. Pointing `python set exec` at a missing or unusable file does not produce it: Stata returns 601 and keeps the previous Python.
7. `python query` gives the Python version without starting Python. Once Python has started, `python set exec` returns 7101 and Stata must be restarted to switch.
8. `help <anything>` in batch mode prints "request ignored because of batch mode" and returns 0, even for a command that does not exist. It cannot serve as evidence. `findfile` and `translate <file> <out>, translator(smcl2txt)` do work in batch mode.
9. On the test machine, the Python that Stata finds by default is 3.15.2. It starts, has no `py-xcore`, and is newer than the library supports. So a first-time user can hit the setup guidance for real. No permanent Python setting is stored in Stata.
10. The Kenya table from `py-xcore` 0.6.0 has 36 rows and 12 columns. Every column is text (an Arrow-backed text type), with no empty and no missing cells. The longest value has 8 characters. Stata's Python tools (`sfi.Frame`) copied it into text variables with the same names and order, and the current frame stayed where it was. `destring TIME_PERIOD OBS_VALUE` then gave whole numbers.
11. `sfi.Frame` does not copy other content safely. A missing cell in a text column makes the copy fail part-way. Missing cells and infinite values in number columns become Stata missing values without any error. A whole number above 2^53 is rounded without any error. A text variable longer than 2045 characters needs a different variable type.
12. An uncaught Python error inside a Stata command surfaces as Stata code 7102. Python can read a Stata macro whose value contains both kinds of quote unchanged, and an `rclass` program returns its `r()` results as planned.
13. A second `net install` of an identical source returns 0 and changes nothing. A changed source without `replace` returns 602, installs nothing, and leaves the first install working.

**Division of work** (from the project charter and the ClickUp task "Agree on the Python library interface", `1gar0bkp3mc`). Only the original `py-xcore` library contacts Data360 and implements Data360 rules. Stata owns command options, setup messages, and the transfer into a frame.

**Decisions that stay open.** Three decisions belong to ClickUp task `1gar0bkp3mc`, not to this plan. The pilot uses a labelled placeholder for each, kept in one place so that the later decision changes one line:

| Open decision | Pilot placeholder | Where it lives |
|---------------|-------------------|----------------|
| Installable Python release | The tested commit of `py-xcore` 0.6.0. The package metadata names `WB-DECIS/py-xcore` as its home, while the tested install came from `tonyfujs/py-xcore`. Which one is the release source is part of this decision. | One constant, repeated in the help file and `README.md` |
| Production service settings | The test service address only. No option to change it. | One constant |
| Library error behavior | Stata shows the library's own error type and message under one Stata failure code. It does not translate library errors. The rule for which Python errors count as library errors is under "Failure codes". | One place in the Python handoff |

One difference to note: the ClickUp task text keeps "setup, list, and download" in the pilot. This plan covers setup and download only. `stdata360 list` comes later, as requested. This plan does not update ClickUp.

## Requirements

| ID | Requirement | Source |
|----|-------------|--------|
| R1 | Install with `net install` from a folder or web address, and remove cleanly with `ado uninstall`. | User request |
| R2 | `help stdata360` is available after install and documents both subcommands, the Kenya example, failure codes, pilot limits, and tested and unverified versions. | User request |
| R3 | `stdata360 check` reports the Stata version, the Python that Stata uses and its version, and whether `py-xcore` is present and is the tested version. It makes no network request and changes nothing. | User request |
| R4 | When Python or `py-xcore` is missing or unsuitable, the user gets a plain message with the exact next command to run. The package never installs Python or a library and never changes a setting. | User request |
| R5 | `stdata360 get` runs the Kenya population query through `py-xcore` 0.6.0 against the test service and creates a new named frame that mirrors the table the library returns. | User request |
| R6 | An existing frame is never overwritten. The command refuses before it contacts the service. | User request |
| R7 | A failed download or transfer leaves no new frame and no leftover temporary frame. The user's current data, current frame, other frames and settings are unchanged. The failure has a nonzero code and an identifiable reason. | User request |
| R8 | Only `py-xcore` contacts Data360 or implements Data360 rules. The Stata side has no web request, builds no query, and validates no Data360 content. | Charter; ClickUp `1gar0bkp3mc` |
| R9 | For the same query and the same Python environment, the frame from Stata equals the table from standalone Python, cell by cell, compared before any rounding. | User request; review P2.1 |
| R10 | The help file, `README.md` and the execution report state which Stata and Python versions are tested and which are not. | User request |
| R11 | The three open decisions keep one labelled placeholder each. No decision is taken here. | User request |

## Design choices for the pilot

These choices keep the Stata side thin. Each one is a pilot choice that the approver can change before work starts.

**Files, at the repository root** (so that the repository itself is the install source):

- `stata.toc` — the list of packages that `net install` reads.
- `stdata360.pkg` — the package manifest.
- `stdata360.ado` — the command.
- `stdata360.sthlp` — the help file.
- `stdata360_handoff.py` — the small Python handoff. It only calls the installed library and copies its result into Stata.

**Syntax.**

```stata
stdata360 check
stdata360 get, agency(string) dataflow(string) key(string) start(string) frame(name)
```

All five options of `get` are required. Stata passes the four query values to the library unchanged and adds no defaults, so no Data360 knowledge sits in Stata. The command accepts any values, but only the Kenya query below is tested and documented. The help file says so.

```stata
stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(kenya)
```

**The frame mirrors the library's table, and the pilot copies text only.** Same columns, same names, same order, same rows, same text. With `py-xcore` 0.6.0 every column of the Kenya table is text, including the year (`TIME_PERIOD`) and the value (`OBS_VALUE`) (fact 10). The help file shows the one line that turns those two into numbers (`frame kenya: destring TIME_PERIOD OBS_VALUE, replace`). Rules for numbers, periods, missing values, precision and metadata are part of the open ClickUp decision, so the pilot does not invent them. Dataset-level metadata (for example source and units) is not transferred.

**The transfer refuses what it cannot copy exactly.** Before any frame exists, the handoff checks the table and stops with `transfer_failed` if:

- any column is not a text column (numbers, true/false, dates and anything else are refused, because Stata's tools would change some of their values without warning, fact 11);
- any cell is missing (an empty text is allowed and is copied as an empty text);
- any text is longer than 2045 characters;
- any column name is not a valid Stata name, or two names are the same.

There is no silent renaming or conversion.

**Publish only when complete.** Order of work inside `get`:

1. Read the options. Check the frame name and that the frame does not exist. No Python and no network yet.
2. Run the setup check quietly. Stop with guidance if it fails.
3. In Python, download the full table into memory through `py-xcore`, and always close the client.
4. Check that the table can be copied exactly.
5. Create a frame under a temporary name, copy the table into it, and confirm that the row and column counts match.
6. Only then rename the temporary frame to the requested name.

On any failure the temporary frame is dropped and the command exits with the failure's code. The user's current frame is never cleared, changed, or switched. The transfer happens in memory and writes no file.

**Order of work inside `check`:**

1. Read Stata's version.
2. Run `python query` under `capture`. Code 111 means Stata finds no Python: stop with `python_unavailable`.
3. Read the Python version from `python query`, before Python starts. Outside 3.11 to 3.14: stop with `python_unsupported`. The user can still switch Python in the same session at this point.
4. Start Python, refresh its file cache (`importlib.invalidate_caches()`), and import the handoff. If the import fails, or the handoff's version differs from the command's version: stop with `handoff_unavailable`.
5. Ask the handoff for the installed `py-xcore` version and commit. Not importable: `pyxcore_missing`. Not 0.6.0: `pyxcore_untested`.
6. Report. If the version is 0.6.0 but the commit differs from the tested one or is not recorded, pass with a warning. If the Python version is supported but is not the tested 3.13, pass with a note. Both decisions are made by one small function in the handoff that takes the versions as inputs, so plain Python tests can cover it.

**Failure codes.** Each planned failure has its own identifier and its own return code, listed in the help file. Step 2 picks the numbers from a range Stata does not use.

| Identifier | Meaning | Code |
|------------|---------|------|
| `syntax` | Missing or invalid option, or invalid frame name | 198 (Stata standard) |
| `frame_exists` | The named frame already exists | 110 (Stata standard) |
| `python_unavailable` | Stata finds no Python (`python query` returns 111) | own code |
| `python_unsupported` | Python is outside 3.11 to 3.14, the range `py-xcore` 0.6.0 declares | own code |
| `handoff_unavailable` | The package's own Python file cannot be loaded, or is from a different version than the command | own code |
| `pyxcore_missing` | `py-xcore` cannot be imported in the Python that Stata uses | own code |
| `pyxcore_untested` | `py-xcore` is installed but is not version 0.6.0 | own code |
| `download_failed` | The library reported an error while the client was created or the data were requested | own code |
| `transfer_failed` | The handoff refused the table, the copied counts did not match, or Stata's Python tools raised an error during the copy | own code |

Which Python errors count as `download_failed` (a placeholder for the open decision on library error behavior): only errors raised while creating the client or calling `get_data`, and only of these kinds: `pysdmx.errors.PysdmxError`, which covers every service error `py-xcore` 0.6.0 defines, and `ValueError`, which the library raises for an invalid key or argument. Which errors count as `transfer_failed`: only the handoff's own refusals and errors raised by the `sfi` copy calls.

Every other Python error is not caught. It surfaces as Stata's own code 7102 with the Python message. It is a defect, not a planned failure, and it still leaves nothing behind (fact 3). This keeps a bug in the handoff from being reported as a download failure, so a test cannot pass for the wrong reason.

**Safety details.**

- Stata hands option values to Python through macros that Python reads. It never pastes them into Python code, so a quote in a user's value cannot run as code.
- Every guidance message that needs a different Python says that Stata must be restarted once Python has started in the session (fact 7).
- The `python_unavailable` message does not depend on `python search`, which also fails in that state. It tells the user to install Python 3.11 to 3.14 themselves (3.13 is the tested one), start a new Stata session, and run `python set exec "<full path to python>"`.
- The `handoff_unavailable` message tells the user to reinstall with `net install stdata360, replace` and restart Stata.
- Both commands return their results in `r()` (for example `r(python_version)`, `r(pyxcore_version)`, `r(endpoint)`, `r(frame)`, `r(N)`, `r(k)`, and the four query values), so tests can assert them.

## Implementation Steps

The steps are numbered across both phases. Write each test first and see it fail before writing the code that makes it pass.

## Phase 1: Installable package and setup check

### 1. Package skeleton, clean install, and test runner

- **Requirements**: R1, R10
- **Files**: `stata.toc`, `stdata360.pkg`, `stdata360.ado`, `stdata360.sthlp`, `stdata360_handoff.py` (new, minimal); `tests/run_pilot_checks.py`, `tests/pilot_install.do` (new).
- **Details**: Create the five package files with the smallest content that installs: a command that accepts `check` and `get` and reports "not built yet" for both, a one-screen help file, and a handoff that holds only its version. Give the command a version line (`*! version 0.1.0`) and the handoff the same version.

  Write the runner in plain Python with the standard library only. It takes the Stata program path, the tested Python path, a new empty run folder, and the install source. It refuses a run folder that is inside the repository or is not empty. For each case it:

  - makes one working folder inside the run folder and **starts Stata there, never in the repository** (fact 2);
  - writes a small wrapper do-file in that folder that sets the paths the case needs and then runs the test do-file from the repository by its full path, so the log has a known name (fact 5);
  - points Stata's install folder (`PLUS`) at an empty throwaway folder inside the working folder, for that session only, and installs the package there with `net install`;
  - reads a pass marker that the test writes to its own file as its last command, treats a missing marker as a failure, and prints the end of the log.

  Every case that uses the package first asserts that `which stdata360`, `findfile stdata360.sthlp` and the handoff's own file path all point inside the throwaway `PLUS`. This also catches a same-named file in one of the user's personal folders, which `profile.do` may place ahead of the install folder. The runner and tests never use a permanent setting. Record in the execution report the Stata version, edition, build date and operating system, and that the user's `profile.do` ran.
- **Test Scenarios**: Happy path: install from a local copy; the command, the help file and the handoff are all found inside the throwaway `PLUS`; `ado uninstall` removes them and `which stdata360` then fails. Edge: the install source path contains spaces. Edge: a second install of the identical source returns 0 and changes nothing. Error: a changed source without `replace` returns 602 and the first install still works. Error: a copy of the source whose manifest leaves out the handoff makes the install case fail. Error: a do-file made to fail on purpose is reported as a failure by the runner.
- **Tests**: `python tests/run_pilot_checks.py --case install --stata <stata> --python <tested python> --run-dir <new folder outside the repository> --source <working copy>`
- **Acceptance criteria**: The install case passes in a session that started outside the repository with an empty install folder. The broken-manifest copy and the deliberately failing do-file are both reported as failures. The user's real install folder has no `stdata360` file before or after, and no log file is left in the repository.

### 2. `stdata360 check` and setup guidance

- **Requirements**: R3, R4, R8, R11
- **Files**: `stdata360.ado`, `stdata360_handoff.py`; `tests/pilot_check.do`, `tests/pilot_guidance.do`, `tests/test_stdata360_handoff.py` (new).
- **Details**: Build `check` in the order given under "Order of work inside `check`". It contacts no service. Put the three placeholders (tested version and commit, test service address, supported Python range) in one clearly labelled block. Write one guidance message per setup failure. Each names what was found (the Python path and version, when there is one), what is needed, and the exact next command for the user, as set out under "Safety details". The library messages give the pinned install command from `README.md`, addressed to the Python that Stata is using. Each message says that stdata360 installs nothing and changes no setting. Fix the return codes in this step.
- **Test Scenarios**: Happy path: the tested environment passes and returns the versions in `r()`. Edge: Python was started in the session before the package was installed, and `check` still passes. Edge: version 0.6.0 with an unknown commit passes with a warning (the test replaces the handoff's version reader). Edge, in plain Python only: the function that decides "tested or not" returns the note for 3.11, 3.12 and 3.14 and no note for 3.13. Error, each in its own fresh session:
  - Stata finds no Python: the runner starts that one Stata process with an emptied `PATH` (fact 6);
  - Python outside the supported range: on the test machine, Stata's default Python 3.15.2 is a real case;
  - a supported Python without `py-xcore`: an empty `uv` environment outside the repository;
  - a version other than 0.6.0: the test replaces the handoff's version reader, since no other release is available;
  - a handoff whose version differs from the command's: the test changes the version the handoff reports.
- **Tests**: `python tests/run_pilot_checks.py --case check` and `--case guidance` (with `--bare-python` and `--unsupported-python` paths); `python -m unittest discover -s tests -v` for the handoff's pure-Python parts.
- **Acceptance criteria**: Each error case returns its own code and prints its guidance. In every case the Python settings, the search path for commands, the working folder, the frame list and the data in memory are the same before and after. No client is created in any case.

## Phase 2: Download, safe failure, and evidence

### 3. `stdata360 get` into a new frame, with safe failure

- **Requirements**: R5, R6, R7, R8, R11
- **Files**: `stdata360.ado`, `stdata360_handoff.py`; `tests/pilot_get_offline.do`, `tests/pilot_stubs.py` (new); `tests/test_stdata360_handoff.py` (extend).
- **Details**: Build `get` in the order given under "Publish only when complete". The handoff gets its client from one small function. Tests replace that function with a stand-in inside Stata's Python session, so the public command has no test-only option. The stand-in records the arguments it receives. Tests compare them with expected values written out independently in the test. Copy the table with `sfi.Frame`, in memory. Catch only the errors named under "Failure codes", in only the places named there. For a caught error, report the library's error type and message and tell Stata which failure occurred, so that Stata exits with that failure's code. Let every other error through.
- **Test Scenarios**: Happy path (offline, made-up text table): the frame has the same columns, order, rows and exact text; the user stays in their current frame; `r()` holds the request and the counts. Edge: the frame name is invalid (198); the frame exists (110) and the stand-in records no call at all; text with accents; an empty text cell; a table with columns but no rows. Error, download: the stand-in raises a real `py_xcore.ServiceUnavailableError`, and separately a `ValueError`; both give `download_failed` and the client is still closed. Error, transfer: a number column; a missing cell in a text column; a text longer than 2045 characters; a column name that is not a valid Stata name; a copy that fails halfway (the test makes the `sfi` write fail after the first column). Each gives `transfer_failed`. Error, unexpected: the stand-in raises a `KeyError`; the code is 7102, not `download_failed`. Run each error once with data in memory and once with none.
- **Tests**: `python tests/run_pilot_checks.py --case get-offline`; `python -m unittest discover -s tests -v`.
- **Acceptance criteria**: After every error case, including the unexpected one, the requested frame does not exist, the frame list equals the list before, and the data signature and the current frame are unchanged. Each planned failure returns its own code. The offline cases need no network.

### 4. Kenya download and comparison with standalone Python

- **Requirements**: R5, R9
- **Files**: `tests/data360_reference.py`, `tests/test_data360_reference.py` (extend); `tests/pilot_get_live.do` (new).
- **Details**: Extend the existing reference command so that the same standalone run also saves the complete returned table as text, without rounding, next to the current year and population file. Keep the current output and its tests working. The record that sits beside it keeps the request, the Python environment, the retrieval time, and a checksum, now for both files. In Stata, run the Kenya `get` into a new frame and compare it with the reference: same request (from `r()` against the record), same Python environment, reference no older than one hour, same columns in the same order, same number of rows, and every cell equal as text, with numbers compared as exact decimals. Then convert year and value to numbers in a copy and confirm they still equal the reference, as the earlier check did. The series checks (labels, consecutive years) stay in the tests. They are not package rules.
- **Test Scenarios**: Happy path: the live frame equals the same-run reference (36 rows and 12 columns were observed on 2026-12-03; the test does not fix these numbers). Edge: the reference path contains spaces. Error (offline, made-up data): a value that differs only beyond what Stata can store as a number; a missing row; a renamed column; a reference made for a different request; a stale reference. Each is rejected for its own reason.
- **Tests**: `<tested python> tests/data360_reference.py <run folder>/reference.csv`, then `python tests/run_pilot_checks.py --case get-live --reference <run folder>/reference.csv`; offline rejection cases under `--case get-offline`.
- **Acceptance criteria**: The live comparison passes with the row count reported. Each offline rejection fails for its named reason. No live value is committed to the repository.

### 5. Help file, README, and full evidence run

- **Requirements**: R2, R10, R11
- **Files**: `stdata360.sthlp`, `README.md`, `stdata360.pkg` (distribution date).
- **Details**: Complete the help file: purpose, the pilot notice (test service, tested library version, not a release), syntax, the Kenya example with the one-line conversion to numbers, the setup steps the user does themselves, the failure codes, what a failure leaves behind (nothing), the pilot limits (text columns only), and the tested and unverified versions from this plan as updated by the runs. Replace "Installation and usage instructions will be added later" in `README.md` with install, setup and usage sections, and keep the existing verification section. State the three open decisions as open. Then run every case in one new run folder and record the results. The earlier verification checks must run from the repository root, so the runner gives them their own session there, selects Python for that session only, and moves the log into the run folder. After the branch is pushed, repeat the install case from the GitHub address of that branch. Ask the project owner to type `help stdata360` once in the Stata window after a clean install and record the answer in the execution report.
- **Test Scenarios**: Happy path: after a clean install, `findfile stdata360.sthlp` points inside the throwaway `PLUS`; that installed file converts to plain text with `translate` without error; the text contains both subcommands, the Kenya example, every failure identifier, and the tested versions. Edge: the install command in the help file matches the pinned commit constant. Error: none. `help stdata360` itself is not asserted, because it cannot fail in batch mode (fact 8).
- **Tests**: `python tests/run_pilot_checks.py --case all --live ...`; `python -m unittest discover -s tests -v`; `--case regression` for `tests/verify_data360_offline.do`.
- **Acceptance criteria**: All required evidence rows pass in one run. The earlier verification checks still pass. The execution report lists the tested and unverified versions.

## Testing Strategy

- **Outside the repository.** Every pilot session starts in its own folder inside the run folder, because Stata and Python look in the current folder before the install folder. Each case first proves that it is using the installed files.
- **Offline first.** Install, setup guidance and safe failure use made-up data and stand-in clients, so they run without the service. A live failure is classified by running the standalone reference first: if that fails, the cause is the service or the library, not the package.
- **A fresh Stata session per environment.** Stata starts Python once per session, so each Python case (tested, bare, unsupported, none) needs its own batch session. The runner does this.
- **Throwaway install folder.** Every session installs into an empty folder inside its working folder. The user's real install folder and settings are not used.
- **Own pass markers.** Batch Stata returns success even when a do-file fails, so each case writes a marker file only on success.
- **Each failure has its own code.** Tests assert the specific code, never "any nonzero". One test proves that an unexpected error is not reported as a planned failure.
- **Same-run reference.** Live values are compared with a reference made in the same hour by the same Python. Nothing live is stored as a fixed expectation.
- **Existing checks keep passing.** `tests/verify_data360.do`, `tests/verify_data360_offline.do` and the Python unit tests are regression checks.

Dependencies used by the tests and the package: Stata's built-in Python tools (`sfi`, shipped with Stata 16 and later), the Python standard library, `uv` for test environments (already used in `README.md`), and the tested `py-xcore` environment with its own dependency `pysdmx`, whose error class the handoff names. No new library is added.

## Documentation Checklist

- [ ] `stdata360.sthlp`: syntax, Kenya example, setup, failure codes, pilot limits, tested and unverified versions.
- [ ] `README.md`: install, setup and usage; the pilot notice; how to run the pilot checks. Note that `README.md` had uncommitted local formatting edits when this plan was written. Commit or set them aside before Step 5.
- [ ] Execution report: Stata version, edition, build date and operating system; Python and library versions; results per evidence row; anything that stayed unverified, including the manual `help` check.
- [ ] No credentials, licence details, personal paths or live reference data in any committed file.

## Risks & Mitigations

| Risk | Mitigation |
|------|------------|
| A test runs the working copy and not the installed package, so a broken install passes (fact 2). | Sessions start outside the repository. Every case asserts that the command, help file and handoff come from the throwaway `PLUS`. A broken-manifest copy must fail. |
| Stata uses a different Python from the one that has `py-xcore`. Seen on the test machine: default Python 3.15.2 without the library. | `check` shows the Python path and version and gives the exact next command. The comparison in Step 4 requires the same environment record on both sides. |
| The user fixes the Python setting but Python already started in the session. | `check` reads the version before starting Python. Every guidance message says when a new session is needed. |
| Python started before the package was installed, or the package was updated in a running session, so Python does not see the right handoff. | `check` refreshes Python's file cache before the import and compares the handoff's version with the command's. A mismatch gives `handoff_unavailable` with "reinstall and restart Stata". |
| A handoff bug is reported as a download failure, and a test passes for the wrong reason. | Only named error kinds in named places are caught. A test proves that a `KeyError` is not reported as `download_failed`. |
| The library returns something other than complete text columns. | The pilot refuses it before a frame exists. Covered by offline tests. Wider support waits for the open decision. |
| Version "0.6.0" does not identify one commit. | `check` shows the recorded commit and warns when it differs or is unknown. The release itself is an open ClickUp decision. |
| Text values for year and population surprise users. | Stated in the help file with the one-line conversion. The lasting rule is part of the open ClickUp decision. |
| The test service is down or the data change between runs. | Same-run reference within one hour, one retry, and a clear split between service failure and package failure. |
| The repository is public, so a pushed branch can be installed by anyone who has the address. | The help file and `README.md` label the package as a pilot on the test service. No announcement, tag or release. The library still needs repository access. |
| The user interrupts a long download. | The frame under a temporary name is dropped when the program ends. This is not covered by an automated test and stays listed as unverified. |

## Out of Scope

- `stdata360 list`, keyword search, bulk download and cached results.
- Other datasets, other frequencies, an end period, filters, dataset versions, and helpers that build a series key.
- Columns that are not text, missing cells, very long text, numeric conversion, period handling, variable labels and metadata transfer.
- A `replace` option, an option to choose the service, and the production service.
- Installing Python or `py-xcore` for the user, or changing any Stata setting.
- Translating library errors into Stata messages.
- Public release: SSC, a version tag, an announcement.
- Verification on Windows, Linux, older Stata versions and other Python versions. These stay listed as unverified.
- Any change to `py-xcore`.
- Creating or updating ClickUp tasks, GitHub issues or pull requests as part of this plan. An implementation pull request will need a ClickUp subtask under the project rules in `AGENTS.md`; choosing or creating it is a separate step for the project owner.

## Plan Review Record

Reviewed on 2026-12-03 by an independent plan critic that ran its own probes in StataNow 19.5 MP with the tested Python. It reported one blocking finding (P1), four significant (P2) and four minor (P3). The project owner asked for all nine to be addressed. This version does so:

| Finding | What was wrong | What changed in this plan |
|---------|----------------|---------------------------|
| P1.1 | Sessions started in the repository would test the working copy, not the install. | Sessions start outside the repository; every case proves it uses the installed files; a broken-manifest case must fail; the earlier checks get their own session (Step 1, Step 5, V1, V8). |
| P2.1 | The planned way to produce "no Python" does not work. | The runner empties `PATH` for that one process; `check` maps Stata's code 111 to `python_unavailable`; the message no longer depends on `python search` (Step 2, V3). |
| P2.2 | `help` cannot fail in batch mode. | Evidence is now the installed help file's location and content; one manual look is a separate, non-required row (Step 5, V7, V11). |
| P2.3 | The allowed column types were wider than needed and missing cells were undefined. | The pilot copies complete text columns only and refuses everything else before a frame exists (Design choices, Step 3). |
| P2.4 | "Library error" was not defined. | The error kinds and places are named; everything else surfaces as Stata's 7102 and is tested (Failure codes, Step 3, V5). |
| P3.1 | A second identical install is not refused. | The scenario now states the two real outcomes (Step 1). |
| P3.2 | The handoff is not found if Python started before the install. | `check` refreshes Python's file cache and compares versions; new `handoff_unavailable` failure; new test case (Step 2, V2). |
| P3.3 | Batch log names and the user's `profile.do`. | One working folder and one wrapper do-file per case; marker in its own file; `profile.do` noted in the report (Step 1). |
| P3.4 | "Supported but untested Python" could not be run through Stata. | The decision is a plain Python function with its own unit test; those Python versions stay unverified (Step 2). |

## Completion Contract

### Outcome

From an empty install folder, `net install stdata360` gives an installed help file, a `stdata360 check` that reports the setup or says exactly what to fix, and a `stdata360 get` that puts the Kenya population series from the Data360 test service into a new named frame. That frame equals the table from standalone Python for the same query. Every failure leaves no partial result and leaves the user's data, frames and settings as they were.

### Verification Surface

| ID | Phase | Evidence Required | Command/Artifact | Required |
|----|-------|-------------------|------------------|----------|
| V1 | 1 | Clean install from a local copy, in a session started outside the repository with an empty install folder: the command, help file and handoff all resolve inside that folder; `ado uninstall` removes them; a copy whose manifest omits the handoff fails; the user's real install folder is untouched. | `python tests/run_pilot_checks.py --case install` | yes |
| V2 | 1 | In the tested environment, `stdata360 check` passes, returns the Stata, Python and `py-xcore` versions, and creates no client. It also passes when Python started before the install. | `--case check` | yes |
| V3 | 1 | Five setup problems (no Python found, Python outside the supported range, handoff from another version, library missing, library not the tested version) each give their own code and a message with the exact next command. Settings, frames and data are unchanged. | `--case guidance` | yes |
| V4 | 2 | Offline: a made-up text table becomes a frame that mirrors it; an existing frame name is refused with code 110 before any client call. | `--case get-offline` | yes |
| V5 | 2 | Offline: two kinds of library error give `download_failed`; five kinds of uncopyable or half-copied table give `transfer_failed`; an unexpected error gives 7102 and not a planned code. All leave no requested frame and no leftover frame, and leave the data signature, current frame and settings unchanged. | `--case get-offline` | yes |
| V6 | 2 | Live: the Kenya frame from Stata equals the same-run standalone Python table: same request, same environment, same columns, rows and cells, compared before rounding and again as numbers. | `<tested python> tests/data360_reference.py <run folder>/reference.csv`, then `--case get-live` | yes |
| V7 | final | After a clean install, the help file found inside the throwaway install folder converts to plain text without error and documents both subcommands, the Kenya example, every failure identifier, and the tested and unverified versions. | `--case install` help assertions | yes |
| V8 | final | The earlier verification checks still pass, run from the repository root in their own session, with the log moved out of the repository. | `python -m unittest discover -s tests -v`; `--case regression` | yes |
| V9 | final | Clean install from the GitHub address of the pushed branch passes the same assertions as V1. Runs only after the project owner approves the push. | `--case install --source <GitHub raw address of the branch>` | yes |
| V10 | final | The execution report records the Stata version, edition, build date and operating system, the Python and library versions, and the list of what stays unverified. | `.cg-docs/work-reports/2026-12-03-stdata360-installable-pilot.md` | yes |
| V11 | final | The project owner types `help stdata360` in the Stata window after a clean install and the help page opens. Until then it is listed as unverified. | Owner's answer, recorded in the execution report | no |

### Constraints

| ID | Phase | Constraint | Check |
|----|-------|------------|-------|
| C1 | final | Only `py-xcore` contacts Data360. | Search the package files: no web command or web address use in Stata code other than passing the service address to the library; the handoff imports no network library. Stand-in call counts in V2 to V5. |
| C2 | final | No Data360 rule on the Stata side. | Read `stdata360.ado` and `stdata360_handoff.py`: no query building, no validation of codes or periods, no parsing of service responses. |
| C3 | final | Nothing is installed automatically and no user setting changes. | Search the package files for `set`, `python set`, `sysdir set`, `shell`, `pip` and `net`. Before and after comparisons in V3 and V5. |
| C4 | 2 | An existing frame is never overwritten, and there is no `replace` option. | V4; read the syntax line. |
| C5 | final | The pilot runs only with `py-xcore` 0.6.0 and only against the test service. | V3; one labelled block of placeholders; no service option in the syntax. |
| C6 | final | The three open decisions under ClickUp `1gar0bkp3mc` stay open and labelled as placeholders. | Read the help file and `README.md`. |
| C7 | final | Earlier tests keep their behavior, and no live value or reference file is committed. | V8; `git status` and the list of changed files. |
| C8 | final | Run folders, throwaway install folders, test environments and batch logs live outside the repository. | Runner refuses a run folder inside the repository; `git status` shows no log or run file. |
| C9 | final | No ClickUp task or GitHub issue is created or updated by this plan's steps. | Execution report. |

### Boundaries

- Allowed: the five package files at the repository root; new and extended files under `tests/`; `README.md`; the execution report; throwaway folders and Python environments outside the repository; read-only requests to the Data360 test service through `py-xcore`.
- Out of scope: `stdata360 list`; other datasets; columns that are not complete text; the production service; conversion and metadata rules; a `replace` or service option; installing Python or libraries for the user; changing settings; public release; changes to `py-xcore`; ClickUp and GitHub items.

### Iteration Policy

1. Finish Phase 1 before Phase 2. Do not start `get` until V1 to V3 pass.
2. Run offline checks before live ones. When a live check fails, run the standalone reference first to tell a service or library failure from a package failure.
3. Planned alternative, allowed without asking: if a later Stata or platform does not install or find the separate Python file, place the handoff inside the ado-file instead and record the change in the execution report.
4. Retry a temporary service failure once.
5. Under deviation policy `ask`: pause and ask before any other change to the syntax, the pinned library version, the service address, the text-only mirror rule for the frame, the failure identifiers, the rule for which errors are caught, or the scope.
6. Push the branch only when the project owner says so. V9 waits for that.

### Blocked-Stop Conditions

- Stata cannot run in batch mode, or its Python support is not available.
- `py-xcore` 0.6.0 at the tested commit cannot be installed (for example, no access to its repository).
- The test service is unreachable after one retry. V6 is then blocked; offline work continues.
- The live Kenya table is no longer made of complete text columns, so the pilot's transfer rule refuses it.
- Making something work would need a web request from Stata, a Data360 rule in Stata, an automatic install, or a changed user setting.
- A step would need one of the three open ClickUp decisions to be taken.
- A required evidence row still fails after one correction, or could only be marked as passed by reading code and not by running a check.
- A needed deviation has no approval.
