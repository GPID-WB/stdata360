---
date: 2026-12-26
title: "Guided choice: find data step by step, with clicks or in a dialog box"
status: active
completed-phases: []
scope: "Standard"
brainstorm: null
language: "both"
estimated-effort: "medium"
deviation-policy: "ask"
artifact-schema-version: 1
phases: 2
tags: [stata, python, py-xcore, dialog, availability, usability]
---

# Plan: Guided choice: find data step by step, with clicks or in a dialog box

## Objective

A user goes from a dataset to its data without remembering or typing a code:

```stata
stdata360 choose, agency(WB.DEC) dataflow(DF_WDI_POPULATION)
db stdata360
```

The first line shows a guided path of links in the Results window. The second opens a dialog box. Both use the same Python code and both build the same `stdata360 get` command. ClickUp 1gar0bkq4bh; version 0.7.0.

## Context

**Why.** The owner tested 0.6.0 and found it very difficult to follow, but liked the links. **Root cause:** `describe` does not remember what was chosen. The user must remember each code, scroll back for the `get` command and put it together; and codes that have data one by one may have none together.

**What solves it.** After each choice, Data360 can say which codes still have data and how many rows are left. One question at a time, the next step always at the bottom, and the command builds itself.

**Trial.** The owner tried both on 26 Dec 2026 and approved building both, with a "Download" link. The trial is in `~/temp/stdata360-step4/explore/proto`; it shows the idea and is not package code.

**Probes on 26 Dec 2026** (test service, py-xcore 0.9.0, StataNow 19.5; files in `~/temp/stdata360-step5a/probes`).

| Question | Result | Consequence |
|---|---|---|
| Is the number of rows right after some choices? | Yes. It equals the real download in all 11 cases compared: four datasets, one or two countries, several codes, years, an attribute, and choices without data. | Show it at every step. |
| Do years change the answer? | Yes. Kenya's population: 101 rows, 6 for 2015 to 2020, 0 from 2090. | `start()` and `end()` belong in `choose`. |
| Several codes in one column? | Yes: Kenya and the United States, 202 rows. | "add another" next to "change". |
| A code without data next to one with data (`KEN ESCOM`)? | The answer lists only `KEN`, with its rows. | Say which chosen code has no data. |
| A dataset that does not say which codes hold data (`DF_BREADY`)? | 404, also with a choice. | `choose` cannot guide there; it says so and links to `describe`. |
| How long are the lists of codes with data? | Areas: 182 to 265. Everything else: at most 30. No first letter has more than 33. | First letters for lists over 40. |
| How long does a click take? | 1.5 to 2 seconds. Python alone takes 1.1, because the private Python has no compiled files (1 for 2,387 modules) and compiles the libraries again each time. In a copy with them: 0.35. | Decision 3. |
| How long does a download take? | 512 rows: 2.5 seconds. 168,164 rows: 8.5. The full population dataset has 3,077,975 rows and was not tried. | Decision 2. |
| Do names survive in the lists of a dialog? | "$3.00 (2021 PPP)" does. `$` before a letter loses text, and a backtick makes Stata refuse the name. Both are kept when `$` before a letter, `_` or `{`, and every backtick, get a backslash and `macval()` is used. | Rule for the dialog. Tested on Stata lists in batch mode, not yet inside a dialog. |
| Do dialogs open without Stata's own window? | No. Batch Stata answers "not possible in Stata(console)", code 8005. | The links are the main way; the dialog is an addition. |
| How long can a line with links be? | Above about 1,000 characters Stata shows the link's raw text. | Rule below. |

## Decisions for the owner

The owner approved the recommendation of each of the three, and the helper plan, on 26 Dec 2026. Already decided before: build both ways; a link may start a download when it is clearly labeled and shows the number of rows.

1. **Name, and where the links of `datasets` lead.** *Recommended:* `stdata360 choose`; a click in `datasets` opens `choose`, which has a link to `describe`. The user then meets the easy way first. `describe` stays the same, as a reference and for do-files. Alternative: the links keep leading to `describe`; this leaves the hard way first.
2. **A limit on the "Download" link.** *Recommended:* it appears up to 200,000 rows (about 10 seconds). Above that, the screen asks for one more choice and still shows the command, which works as always. Alternative: no limit; one wrong click could then ask for 3 million rows.
3. **Faster commands.** *Recommended:* `stdata360 setup` also makes the compiled files, for a new and for an existing private Python. Every stdata360 command then takes about 0.7 seconds less. It costs 52 MB more in stdata360's own folder. The user types `stdata360 setup` once after the update. It can be undone: without those files everything works as today. Alternative: leave it out, and each click keeps waiting for the same work.

## Rules between the files

The rules of the plans of steps 2 to 4 stay, except as said here. Code and tests use these as written.

**Command.** `stdata360 choose, agency(string) dataflow(string) [filters(string) start(string) end(string) column(string) keep(string) add letter(string) search(string)]`

- `filters()`, `start()` and `end()` mean what they mean in `get`, and go through the same checks.
- `column()` opens one column. `keep()` lists columns for which the user keeps all codes. `add` adds the next click to the column's codes instead of replacing them. `letter()` and `search()` shorten a long list. The links write these options; users seldom type them, except `search()`.
- `column()` and `keep()` accept only dimensions that `filters()` accepts. A column cannot be in both `filters()` and `keep()`. `add`, `letter()` and `search()` need an open column. Any mistake stops with 198 or 8371, as in `describe`.
- Nothing is remembered between commands. Every link holds the whole state, so an old link in the Results window still works, and nothing can become out of step.
- Returned: `r(N)` rows of the selection (missing when Data360 does not say), `r(filters)`, `r(command)`, and the usual `r(agency)`, `r(dataflow)`, `r(endpoint)`, `r(version)`, `r(pyxcore_version)`, `r(python_version)`. No frame is made.

**Request and result.** New mode `choose`: `endpoint`, `agency`, `dataflow`, `filters`, `start`, `end`, `column`, `keep`, `add`, `letter`, `search`, `view` (`screen` or `dialog`). The result gives `message_lines`, `rows`, `filters` and `command`. No data file.

**Steps in Python.** One client, always closed; only the public `get_schema` and `get_availability`.

1. Read the structure; check the names; ask for availability with the choices and years.
2. Check the answer with the same function as `describe`. With choices, one thing changes: a count of zero means "nothing for this selection", not "no data in the dataset".
3. The state of each dimension that `filters()` accepts: *chosen* (in `filters()`), *kept* (in `keep()`), *only option* (one code left, and that code can go into `filters()`), or *open*.
4. The open column is `column()`, or else the first open one in the order of the key.
5. Its list holds the codes that still have data with all OTHER choices. For a column that is already chosen, this needs a second question without that column.
6. The command holds the chosen codes and the "only option" codes, in key order; then filters on attributes that the user typed; then the years. It never holds `<code>`.

**What is shown**, from top to bottom:

- The open column: its name, how many codes still have data, and one code per line as a link with its name. The total (`_T`) comes first, then by name. Then "keep all of them".
- More than 40 codes: the first letters as links, six per line. Codes without a name, or whose name starts with no letter from A to Z, are under "other"; a letter with an accent counts as its plain letter. One line shows how to use `search()`, which looks in codes and names and ignores capital letters. At most 300 codes; then one line says how many are left.
- The table of all dimensions: the chosen names and codes with "change" and "add another"; "only option"; "all N" with "choose"; or "N options" with "choose". Columns without a list of codes say that everything comes back.
- The years with data in this selection, and how to add `start()` and `end()`.
- "This selection has N rows.", then the links "Download" and "Start again", then a link to `describe`.
- The command, wrapped by Stata, in full.

**Other rules.**

- A selection without rows: no "Download"; the text says so and points to "change". A chosen code that has no data while others do is named.
- Data360 does not say which codes hold data (404): one clear sentence and a link to `describe`, code 0, `r(N)` missing.
- "Download" follows decision 2 and runs exactly the command that is shown, so its frame is the next `data360_1`, `data360_2`. It is the only link of the package that downloads. It always stands on the same line as the number of rows.
- Texts and links follow step 4: every text from the service passes through `screen()`; a link needs safe parts. A code that is unsafe or outside the official list is shown as text, with the reason, and never enters a command.
- No printed line is longer than 900 characters. Where a link would be longer, the text says to type the command.

**Dialog** (`stdata360.dlg`, new file in `stdata360.pkg`).

- Agency (starts with `WB.DEC`) and "List datasets"; the dataset; left, the columns with their state; right, the codes of the selected column; "Choose", "Add", "Keep all" and "Start again"; the number of rows; years and frame name; the buttons Download, Copy (puts the command on the clipboard) and Cancel. Help opens the help file.
- It holds no rule about data. Each action runs `stdata360 choose` through one internal subcommand, `stdata360 dialog_fill`, which puts the answer of `view=dialog` in the lists. The help file does not present that subcommand as a command.
- Names in lists follow the rule in the table of probes.
- One action at a time: while an answer is on its way, other clicks do nothing. If a request fails, a box says so, the message is in the Results window, and the lists stay as they were.
- The limit of decision 2 also holds for its Download button: above it, a box asks for one more choice; Copy still works.
- Its window opens with `db stdata360` and through a link in the help file. Where Stata has no windows of its own, the help file points to `choose`.

**Setup** (decision 3). After the libraries are installed and checked, setup compiles them, inside its own folder only, and writes that in the ready file. An existing private Python that matches but lacks that line gets only this step; the message then says what was done instead of "Nothing was changed". If compiling fails, setup still succeeds, because everything works without it, and the log says so.

## Requirements

| ID | Requirement | Source |
|----|-------------|--------|
| R1 | From a dataset to its data with clicks only | Owner, 26 Dec 2026 |
| R2 | Each list shows only codes that still have data with the other choices; the number of rows is always visible and right | Root cause |
| R3 | The finished command is always visible and equals what "Download" runs | Root cause |
| R4 | A dialog box does the same, with the same answers | Owner, 26 Dec 2026 |
| R5 | No click downloads by surprise | Owner; decision 2 |
| R6 | "Not known" and "no data" are never confused; failures give clear messages and change nothing | Step 4 |
| R7 | Every name arrives as the service gives it, also in the dialog | Step 4 |
| R8 | `get` and `describe` give the same results as in 0.6.0 | Shared code changes |
| R9 | Commands start faster | Decision 3 |

## Phase 1: Package code

### 1. `choose` in Python and Stata

- **Requirements**: R1, R2, R3, R5, R6, R7, R8
- **Files**: `stdata360_handoff.py`, `stdata360.ado`, `tests/test_stdata360_handoff.py`; the version in its four places
- **Tests**: `unittest` on the handoff file; first change `availability()` to accept choices, and run all old tests unedited; only then add the mode
- **Acceptance criteria**: every rule above has a test that fails when the rule is removed; old tests change only in the version, the menu text and the links of `datasets`

### 2. The dialog

- **Requirements**: R4, R5, R6, R7
- **Files**: `stdata360.dlg`, `stdata360.ado`, `stdata360.pkg`, `tests/`
- **Details**: a test drives the dialog's own programs in a Stata window that the test opens and closes, with the stand-in client. What can run in batch mode (the filling of the lists) is also tested there.
- **Acceptance criteria**: the dialog's command equals that of `choose` for the same choices; the special names arrive unchanged; a failed request leaves the lists as they were

### 3. Setup with compiled files

- **Requirements**: R9
- **Files**: `stdata360_setup.sh`, its copy in `stdata360.ado`, `tests/test_stdata360_setup.py`, `tests/pilot_setup.do`, `tests/pilot_setup_live.do`
- **Acceptance criteria**: a new and an existing private Python both get the files; a second setup changes nothing; start time measured before and after

## Phase 2: Tests, documents and proof

### 4. Stata tests

- **Requirements**: R1, R2, R3, R5, R6, R7, R8
- **Files**: `tests/pilot_choose_offline.do`, `tests/pilot_choose_live.do`, `tests/pilot_stubs.py`, `tests/run_pilot_checks.py`
- **Details**: the tests follow the links as a user would: read the link from the screen, run it, read the next. Live: walk from the first screen to a download for `DF_WDI_POPULATION`, `DF_PIP` and `TN1:MILLED_RICE`; at each step the number of rows equals py-xcore's own answer, and at the end the rows in the frame.

### 5. Documents

- **Files**: `README.md`, `stdata360.sthlp`, `compound-gpid.md`, `compound-gpid.context.md`
- **Details**: `choose` first, as the easy way; the dialog and where it opens; `describe` as the reference; type `stdata360 setup` once after the update

### 6. Review and full check

- An independent review, deliberate errors in a copy, and the full run on the exact pull request commit, installed from GitHub. Closing records before that run.

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| Dialog behaviour cannot be seen in batch mode | The dialog holds no rule; a test in Stata's own window; the owner's test by hand |
| Changing the shared availability check alters `describe` | Old tests run unedited first |
| The wait after each click tires the user | Decision 3; time measured before and after |
| The service changes between two clicks | Every command asks again; `get` still answers for itself |
| Dialogs do not open in Positron | The links do the same; the help file says so |

## Out of Scope

- Listing all agencies (py-xcore issue 60); production service; Windows
- A list of agencies in the dialog; labels in downloaded data
- Changes to py-xcore

## Completion Contract

### Outcome

On a Mac, a user finds and downloads a series with clicks only, in the Results window or in a dialog box, and keeps a command for the do-file.

### Verification Surface

| ID | Evidence Required | Command/Artifact | Required |
|----|-------------------|------------------|----------|
| V1 | Python tests pass | `unittest` on the three test files | yes |
| V2 | All offline Stata cases pass, old and new | `run_pilot_checks.py` | yes |
| V3 | Live: rows and codes at each step equal py-xcore's answers and the final download | case `choose-live` and the old live cases | yes |
| V4 | The dialog's own test in Stata's window | log of that test | yes |
| V5 | Deliberate errors are caught | list in the work report | yes |
| V6 | Independent review has no open finding | review report | yes |
| V7 | V1 to V4 and the live setup on the exact pull request commit, installed from GitHub | commit status and comment | yes |
| V8 | The owner's test: links in Stata and Positron, dialog in Stata | the owner's message, recorded on the pull request | yes |

### Constraints

| ID | Constraint | Check |
|----|------------|-------|
| C1 | Only py-xcore contacts Data360, as a separate program, through its public interface | review |
| C2 | No list of Data360 names or codes in the package files, except examples in the help file and the dialog's first agency | review |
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

- A number of rows differs from the download
- The dialog needs its own rules about data
- A change to py-xcore would be needed
- The test service is down during the live checks
