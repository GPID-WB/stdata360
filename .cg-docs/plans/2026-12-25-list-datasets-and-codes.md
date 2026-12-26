---
date: 2026-12-25
title: "Step 4: list datasets, and show a dataset's columns and codes"
status: completed
completed-phases: [1, 2]
scope: "Standard"
brainstorm: null
language: "both"
estimated-effort: "medium"
deviation-policy: "ask"
artifact-schema-version: 1
phases: 2
tags: [stata, python, py-xcore, datasets, codes, availability]
---

# Plan: Step 4: list datasets, and show a dataset's columns and codes

## Objective

A user who knows only the agency finds the data and downloads it, without leaving Stata:

```stata
stdata360 datasets, agency(WB.DEC)
stdata360 describe, agency(WB.DEC) dataflow(DF_WDI_POPULATION)
stdata360 describe, agency(WB.DEC) dataflow(DF_WDI_POPULATION) column(INDICATOR)
stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) filters(INDICATOR=POP ...)
```

ClickUp 1gar0bkq2jm; version 0.6.0.

## Context

**Root cause.** `get` needs names and codes that only the service knows, and stdata360 has no command that asks for them. py-xcore already has the three functions needed: `get_dataflows`, `get_schema` and `get_availability`.

**Probes on 25 Dec 2026** (test service, py-xcore 0.9.0, StataNow 19.5; files in `~/temp/stdata360-step4/probes`).

| Question | Result | Consequence |
|---|---|---|
| Is py-xcore issue 60 solved? | No. It is open, with no comment and no release after 0.9.0. Listing all agencies fails, and so does `WB.DEC.DG`. `WB.DEC`, `WB.DEC.IG` and `TN1` work. | Decision 4. |
| Can the agencies be found in another way? | Not reliably. The agency lists hold `WB.DEC` and `WB.TEST`, but not `WB.DEC.DG`, `WB.DEC.IG` or `TN1`. The list of data structures fails like the list of datasets. | No detour. |
| How long are the code lists? | Up to 11,828 codes. `DF_PIP` lists 11,828 indicators and 4,201 areas. | A plain dump is useless. |
| Can py-xcore say which codes hold data? | Yes, `get_availability`. `DF_PIP` has data for 13 indicators and 182 areas; `DF_WDI_POPULATION` for 2 indicators and 265 areas. | Decision 3. |
| Is that answer right? | In the four datasets checked, yes. For `MILLED_RICE`, `DF_WF`, `DF_WDI_LABOR` and `DF_PIP`, the codes of every dimension equal those in the complete download, and the row counts agree. `DF_WDI_POPULATION` (3,077,975 rows) was not checked this way. | Show it, as what Data360 reports. A live test repeats the check. |
| What does it cover? | Dimensions, and the first and last period. Not attributes such as `OBS_STATUS`. | For attributes, say "not reported". |
| A dataset with a structure but no data? | Availability answers 404, "Not Found" (`DF_IDS`, `DF_BREADY`, `DF_CSC_ITS_API`), the same words as for an agency that does not exist. A request that matches nothing (rice from 2090) gets another answer: a count of zero. | 404 means "not known"; only a count of zero means "no data". |
| Does py-xcore accept a code outside the official list? | No, it refuses it in `filters()` and in `key()`. | Never suggest such a code. |
| Can a long `get` command be copied from the Results window? | No. Stata breaks a long line and adds `>`. One name on each line, joined with `///`, works in a do-file: Kenya came back, at a window width of 40. | Show it that way. |
| Do filters on attributes work in `get`? | Yes. On `DF_WDI_POPULATION`, `OBS_STATUS=E` gives 101 rows and `OBS_STATUS=A` gives none. | The rule of step 3 is right: any column with a list of codes. |
| Is the order of the dimensions the order of the key? | Yes for the Kenya key. | Show the dimensions in that order. |
| Wrong agency, or lower case? | 404 (`wb.dec`, `NOPE.X`). | A clear message. |
| Are there names that Stata could damage? | Yes: 426 indicators hold `$`, and others a backtick, double quotes or a tab, such as "$3.00 (2021 PPP)". | Names travel only in files. Shown and stored that way, all arrived intact. |
| Are all columns named? | No. `REF_AREA` in `DF_WDI_POPULATION` has no name. | Leave it empty; never invent one. |
| How long does it take? | About 1.5 seconds for structure and availability. | No progress message. |

## Decisions for the owner

Approved by the owner on 26 Dec 2026: the recommendation of each of the four, and the helper plan.

1. **Names of the commands.** *Recommended:* `stdata360 datasets` and `stdata360 describe`. Stata users know that `describe` shows what is inside a dataset. Alternative: `list` and `codes`.
2. **Where the result goes.** *Recommended:* always in the Results window, and in a frame only when the user adds `frame(name)`. Looking up a code is a quick question, and a new frame each time would clutter the session and use up the `data360_1`, `data360_2` names meant for data. Alternative: always make a frame, as `get` does.
3. **Which codes to show.** *Recommended:* only the codes that Data360 reports as holding data; the option `all` shows the complete official list and marks which ones hold data. When Data360 does not say, the official list is shown with that warning. This fixes the cause of the useless long lists. Alternative: always the official list, where most choices lead to "no data".
4. **Listing all agencies while issue 60 is open.** *Recommended:* `stdata360 datasets` without `agency()` asks for everything. Today it stops with a clear message that says why and to list one agency. If the service repairs that entry, and no other is broken, the command works with no change here; if py-xcore repairs it, stdata360 needs only its usual move to the new version. Step 4 closes with listing by agency. Alternative: wait for issue 60 before closing. A detour through other lists treats only the symptom, and it misses agencies.

## Rules between the files

The rules of the plans of steps 2 and 3 stay, except as said here. Code and tests use these as written.

**Commands.**

- `stdata360 datasets [, agency(string) frame(string)]`
- `stdata360 describe, agency(string) dataflow(string) [column(string) all frame(string)]`
- `all` without `column()` stops with 198.
- The checks of `get` for UTF-8, 5,000 bytes and the frame name apply to both. An option that is empty or holds only spaces counts as not given; in `describe`, `agency()` and `dataflow()` then stop with 198. `agency(*)` is the same as no agency. An empty `frame()` means no frame: there is no default name here.

**Request.** Two new modes. After the four `tested_` names come, in this order:

- `datasets`: `endpoint`, `agency`
- `describe`: `endpoint`, `agency`, `dataflow`, `column`, `all` (`1` or empty)

**Result.** When it succeeds, both modes give `table_rows`, `table_columns`, `name_1`, `type_1`, ... with the same strict checks as `get`, but without `text_measures`. Stata also checks that the names, their order and the kinds (text or `double`) are those of the table below. The message file then holds the lines to show, ready for Stata, and the new key `message_lines` holds their number; a file with fewer or more lines gives 8373. The data file holds the table. A failure works as in `get`.

**Tables.** One row for each item. Text as the service gives it; no name is `""`; a number that is not known is missing.

| Command | Columns of the frame | Order of rows |
|---|---|---|
| `datasets` | `agency`, `dataflow`, `version`, `name` | agency, then dataflow, then version, by code |
| `describe` | `column`, `name`, `role`, `in_filters`, `codes`, `codes_with_data` | dimensions in the order of the key, then measures, then attributes |
| `describe, column()` | `code`, `name`, `has_data` | by code |

- `role` is `dimension`, `measure` or `attribute`. `in_filters` and `has_data` are 1 or 0. `codes` is the length of the official list, and missing without a list. All number columns are `double`.
- `in_filters` is 1 exactly when `filters()` accepts the column: it has a real list of codes (`Codelist`), whatever its role, and it is not `TIME_PERIOD`, which py-xcore refuses by itself. The listing and `check_filter_columns()` use the same function for the list of codes, so that they cannot disagree. The order of the checks in `get` stays.
- `has_data` and `codes_with_data` are missing when the answer is not known: always for attributes and measures, and for dimensions after a 404. They are 0 only when Data360 says so. Not known is never written as zero.
- "Has data" means at least one row, even if the value in it is missing.
- `description` texts are left out: they are long, hold line breaks, and the datasets have none.

**Availability.** `describe` asks for the structure, checks `column()`, and then asks for availability. One client for each command, always closed. Only the public `get_schema` and `get_availability`.

| Answer | Meaning | What the user sees |
|---|---|---|
| Codes for every dimension with a list of codes | Known | The codes with data |
| A count of zero and no codes | No data | The structure, zeros, and a note |
| 404 on an address with `/availability/`, after the structure was read | Not known | The structure, the official lists, and a note: Data360 does not say which codes hold data, and the dataset may have none yet |
| Any other failure | A failure | The usual code and message |

- An answer is accepted only if it is about the dataset asked (`reference`), `is_included` is true, and every dimension with a list of codes appears once with at least one code. `TIME_PERIOD` may give a period instead, also when it has a list of codes: its codes with data are then not known (corrected on 26 Dec 2026 after the review of the code). An answer that breaks this, limits a code to certain dates, or has a count that contradicts its codes, stops with 8366. A missing count is fine when there are codes.
- A code with data that is not in the official list is shown with an empty name and a note that `filters()` refuses it. It is never used in an example.
- With `column()`: a dimension shows the codes with data; with `all`, the official list. In every case where the answer is not known or there is no data, the official list is shown and a note says why.
- The period comes from the entry that has a `time_range`. Show the dates it gives, and only the ends it gives; do not turn them into years. Mention `start()` and `end()` only when that column is `TIME_PERIOD`.

**What is refused** with 8371: an unknown `column()` (the message lists the names that exist) and a column without a list of codes. For `TIME_PERIOD` the message points to `start()` and `end()`.

**Messages of failures.**

| Case | Code | Message says |
|---|---|---|
| 404 on the list, with `agency()` | 8371 | No such agency, or it has no datasets. Names must match exactly, with capital letters. |
| Empty list, or 404 without `agency()` | 8372 | The service lists no datasets. |
| The list cannot be read (status 200), without `agency()` | 8366 | py-xcore could not read the list. One incomplete entry can cause this (py-xcore issue 60). Try one agency with `agency()`. |
| The same, with `agency()` | 8366 | The same possible cause. A dataset whose name is known can still be tried with `describe`. |

No message says "check key() or filters()" for a command that has no such option.

**What is shown.** Python writes the lines; Stata only prints them.

- Every text from the service, codes included, passes once through `stata_text()`; the formatting that Python adds does not. A tab or line break becomes a space on screen; the frame keeps the original. Long names wrap (`{p2colset}`, `{p2col}`). One item is one line of the file, so no line grows with the list.
- `datasets`: grouped by agency; each dataset is a link that runs `describe`.
- `describe`: for each column its name, role, number of codes with data and whether `filters()` accepts it; each column with a list of codes is a link that shows its codes. Then the period with data. Then, only when the codes with data are known, a `get` command for a do-file: one option or name on each line, joined with `///`, with every dimension that `filters()` accepts. The code is filled in where only one holds data; elsewhere, or where the line would be too long for the window, it says `<code>`, which `get` refuses with a clear message if it is left there. Dimensions left out are named, with the warning that all their categories come back.
- `describe, column()`: codes and names, then, when known, one example such as `filters(INDICATOR=POP)`.
- A link or a command to copy is made only when every part from the service holds nothing but letters, digits, `_`, `.` and `-`. Otherwise plain text: a click runs a command. A click never starts a download.
- At most 300 lines of codes. Then one line says how many are left and that `frame()` keeps them all.
- One line says that each code has data somewhere in the dataset, but a combination of codes may have none.

**In Stata.** With `frame()`, the table is copied and checked by the same code as in `get`, and the frame is made before the program starts. Without it, no frame is made and the data file is ignored. The parts that `get` and the new commands share (frame name, request file, result, copy) move to small programs. The caller creates every temporary name and file, because Stata removes them when the program that created them ends. It also saves every `r()` result before it reads a file, because reading a file erases them. The order of the steps in `get`, and what Break can interrupt, stay. `get` must not change in any way that a user can see.

**Returned results.** `r(N)` (all rows, also those not shown), `r(frame)` (empty without a frame), `r(agency)`, `r(endpoint)`, `r(version)`, `r(pyxcore_version)`, `r(python_version)`; for `describe` also `r(dataflow)` and `r(column)`.

## Independent review of this plan

Done on 25 Dec 2026 by a fresh Codex Astra at high effort: 13 findings, 9 of them serious. The coordinator repeated the main ones against the library, the tests and the live service, and they were true. All are in the rules above, with three differences:

- *The `get` command to complete* stays, although the review advised to drop it: ClickUp asks for it. Its cause of failure, long lines that Stata breaks, is gone with one name on each line, and that form was tested.
- *Exclusions that pysdmx drops while reading* (`include: false` on one entry) cannot be seen through py-xcore. In the four datasets compared with their complete download every code matched, so none was at work there. The text therefore says "Data360 reports", and the live test compares with complete downloads.
- *Several agencies in one `agency()`* are passed on, not refused: py-xcore and the service accept them.

Report: `~/temp/stdata360-step4/review/report.md`.

## Requirements

| ID | Requirement | Source |
|----|-------------|--------|
| R1 | One command lists the datasets with their names | ClickUp 1gar0bkq2jm |
| R2 | Another shows a dataset's columns and codes, and which columns `filters()` accepts | ClickUp 1gar0bkq2jm; step 3 |
| R3 | The output leads to a working `stdata360 get` | ClickUp 1gar0bkq2jm |
| R4 | A failure gives a clear message, also while issue 60 is open | ClickUp 1gar0bkq2jm; decision 4 |
| R5 | Codes with data are told apart from official codes, and never guessed | Probes; decision 3 |
| R6 | Every name arrives exactly as the service gives it | Probes |
| R7 | A frame only on request; a failure leaves data, frames and settings unchanged | Decision 2; today's rule |
| R8 | `get` gives the same results as in 0.5.0 | Shared code changes |
| R9 | Help file and README describe the two commands | Project practice |

## Phase 1: Package code

### 1. Listing in the Python program

- **Requirements**: R1, R2, R3, R4, R5, R6
- **Files**: `stdata360_handoff.py`, `tests/test_stdata360_handoff.py`
- **Details**: the two modes; the tables; the lines to show; the messages. `download_failure()` learns which command asked, so each message names the right options. One function decides which columns `filters()` accepts.
- **Test Scenarios**: every row of the tables of rules and messages; names with `$`, backtick, quotes, braces, tab and line break; no name; a code list given only by `enum_ref`; a coded measure; `TIME_PERIOD` with a list of codes; every row of the availability table; each reason to refuse an answer; a period with one end only; a code outside the official list; an unreadable list for a reason other than issue 60; 300 and 301 codes; an unsafe name gets no link.
- **Tests**: `.venv/bin/python -B -m unittest tests.test_stdata360_handoff`
- **Acceptance criteria**: each rule has a test that fails when the rule is removed.

### 2. The two commands in Stata

- **Requirements**: R1, R2, R4, R6, R7, R8
- **Files**: `stdata360.ado`; the version in `stdata360.sthlp`, `stdata360.pkg` and `stdata360_handoff.py`
- **Details**: two subcommands; the shared parts of `get` moved to small programs; the message for a missing or wrong subcommand names the new ones; return codes keep their meaning.
- **Test Scenarios**: step 3
- **Tests**: first move the shared parts of `get` and run all its offline cases with no edit at all; only then add the commands
- **Acceptance criteria**: that first run passes. Afterwards only the version number and the text of the menu change in old tests (`pilot_get_offline.do`, two places).

## Phase 2: Tests, documents and proof

### 3. Stata tests

- **Requirements**: R1, R2, R3, R4, R5, R6, R7, R8
- **Files**: `tests/pilot_*.do`, a new `tests/pilot_list_offline.do` and `tests/pilot_list_live.do`, `tests/pilot_stubs.py`, `tests/pilot_child.py`, `tests/run_pilot_checks.py`
- **Details**:
  - The stand-in client gains `get_dataflows`, `get_schema` and `get_availability`, with real pysdmx classes.
  - Offline: each command with and without `frame()`; the frame cell by cell, with its types; special names on screen and in the frame; each failure and its code; a frame name in use; no room for a frame; Break during the program and then a second try; too few or too many lines to show; data, frames and settings unchanged. The runner today expects one `get` request per call: it must record which function was called, with what, and that the client was closed.
  - Live: `datasets` for `WB.DEC` and `TN1` equal py-xcore's own list. For `MILLED_RICE` and `DF_WDI_LABOR`, the test starts from every dimension of the structure and compares codes, both ways, row count and period with the complete download. `DF_BREADY` shows its structure and the "not known" note. The `get` command that `describe` shows, completed in a do-file, gives rows. For the full list, the message of decision 4 passes only if py-xcore, asked separately, fails in the same way; otherwise the list must be equal.
- **Tests**: `run_suite.sh`, copied to `.dispatch/step4/`, with cases `list-offline` and `list-live`. Independent cases run side by side, at most six at once, as today.
- **Acceptance criteria**: all cases pass, old and new.

### 4. Documents

- **Requirements**: R9
- **Files**: `README.md`, `stdata360.sthlp`, `compound-gpid.md`, `compound-gpid.context.md`
- **Details**: the path from finding to downloading, with Kenya; the frame and how to search it, such as `frame codes: list if strpos(lower(name), "poverty")`; codes with data against official codes; the agencies that can be listed on 25 Dec 2026 and why `WB.DEC.DG` cannot; results and codes.
- **Tests**: version test; every option and `r()` result of the ado-file is in the help file
- **Acceptance criteria**: every example was run as written.

### 5. Review and full check

- **Requirements**: R1, R2, R3, R4, R5, R6, R7, R8, R9
- **Files**: none, except fixes; closing records in `.cg-docs/` and `roadmap.json` before the final check
- **Details**: an independent review; deliberate errors in a copy, among them: show the official list as available, write "not known" as zero, treat any failure of availability as "not known", accept an answer about another dataset, suggest a code outside the list, let the listing and `filters()` use different rules, make a link from an unsafe name, skip the type check of the copy; the full run on the exact pull request commit, installed from GitHub.
- **Tests**: `.dispatch/step4/run_suite.sh`, mode `all`; `unittest` on the three test files
- **Acceptance criteria**: the verification surface below, then the owner's test. No merge before the owner says so. Merge commit, not squash.

## Testing Strategy

Python tests for each rule; Stata tests in batch mode with a stand-in client and no network; live checks against py-xcore's own answers. Tests never touch `~/.local/share/stdata360` or the permanent Python setting.

## Documentation Checklist

- [x] README and help file: commands, options, frames, results, codes
- [x] Comments at the top of `stdata360.ado` and `stdata360_handoff.py`
- [x] Version 0.6.0 in its four places
- [x] `compound-gpid.md` current focus; context file; roadmap; execution report

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| Moving shared code changes `get` | Its offline tests pass unedited before anything is added; live tests; review |
| The service reports availability wrongly, or in a form py-xcore reads wrongly | Strict checks of the answer; live comparison with complete downloads; the text says "Data360 reports"; `get` never refuses a code for lack of data |
| The user picks codes that have data one by one but not together | One line in the output and in the help file; `get` already answers 8372 |
| A name breaks the screen or runs as a command | Escaped text; links only from safe names |
| Issue 60 stays open | Listing by agency works; the message says why |

## Out of Scope

- Changes to py-xcore or the service, and any detour around issue 60
- Codes that have data for a chosen country (py-xcore can do it: a good later step)
- A word search inside the command; the frame does it
- Labels in the data that `get` downloads; the production service; Windows
- The message of `get` for a dataset with no data at all, which today suggests a wrong selection

## Completion Contract

### Outcome

On a Mac, a user lists an agency's datasets, sees a dataset's columns and the codes that hold data, and builds a working download from what they saw.

### Verification Surface

| ID | Evidence Required | Command/Artifact | Required |
|----|-------------------|------------------|----------|
| V1 | Python tests pass | `unittest` on the three test files | yes |
| V2 | All offline Stata cases pass; those of `get` change only in version and menu text | `run_pilot_checks.py` | yes |
| V3 | Live: lists and codes equal py-xcore's answers and the complete downloads | cases `get-live`, `list-live` | yes |
| V4 | Deliberate errors are caught | list in the execution report | yes |
| V5 | Independent review has no open finding | review report | yes |
| V6 | V1 to V3 and the live setup on the exact pull request commit, installed from GitHub | commit status and comment | yes |
| V7 | The owner's test: Stata from the Dock, and Positron | the owner's message, recorded on the pull request | yes |

### Constraints

| ID | Constraint | Check |
|----|------------|-------|
| C1 | Only py-xcore contacts Data360, as a separate program, through its public interface | review |
| C2 | No list of Data360 names or codes in the package files, except examples in the help file | review |
| C3 | No test switch in the package files | review |
| C4 | Tests leave `~/.local/share/stdata360` unchanged | runner's own check |
| C5 | Works with Stata 16 commands (`version 16`) | review; not run on Stata 16 |

### Boundaries

- Allowed: the package files, `tests/`, `README.md`, `compound-gpid.md`, `compound-gpid.context.md`, `.cg-docs/`, `roadmap.json`
- Out of scope: everything listed under Out of Scope

### Iteration Policy

1. A failed check: find the cause, fix it there, run the check again.
2. A finding that shows a decision above is wrong: stop and show the owner the evidence.
3. Any new commit after the final check needs a new full run.

### Blocked-Stop Conditions

- Availability differs from a complete download
- A change to py-xcore would be needed, beyond issue 60
- The test service is down during the live checks
