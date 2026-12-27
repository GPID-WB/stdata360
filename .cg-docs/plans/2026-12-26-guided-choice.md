---
date: 2026-12-26
title: "Guided choice: find data step by step, with clicks or in a dialog box"
status: completed
completed-phases: [1, 2]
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
| Do names survive in the lists of a dialog? | "$3.00 (2021 PPP)" does. `$` before a letter loses text, and a backtick makes Stata refuse the name. Both are kept when `$` before a letter, `_` or `{`, and every backtick, get a backslash and `macval()` is used. | Not enough: the plan's check found names that still change, such as `$S_DATE`. Putting each name into its place in the list from a Stata scalar, and reading it with `macval()`, kept all 11 difficult names, also inside a dialog. Rule for the dialog. |
| Do dialogs open without Stata's own window? | No. Batch Stata answers "not possible in Stata(console)", code 8005. | The links are the main way; the dialog is an addition. |
| How long can the command in one link be? | 253 characters. From 254, Stata prints the raw link, in every form of link, in its window too. A click path in `DF_WDI_LABOR` (ten columns) needs up to 271; with shortened option names, up to 248 with a letter included. | Rule below; `get` and `choose` accept shortened option names. |
| How many links fit on one line? | The commands together, each counted with 5 bytes more, may have 762 bytes on one screen row; from 763 the last link prints raw. Exact in 215 random lines, at any line size. Labels, other marks and plain text do not count: a line of 12,000 characters with one link works. | Rule below, with a margin. |
| Do the links work in Positron? | Its Stata extension (0.1.3) sends the output as plain text: only the label of a link arrives, without its command. Same result in the server of VS Code. | The screen must also work without clicks: see "Without clicks". |
| Do years mean what the user expects? | June 2015 to January 2020 gives 2016 to 2019 for yearly data: only years that lie fully inside. The number of rows is still right. | Show the years asked for and the years with data. |

## Decisions for the owner

The owner approved the recommendation of each of the three, and the helper plan, on 26 Dec 2026. Already decided before: build both ways; a link may start a download when it is clearly labeled and shows the number of rows.

1. **Name, and where the links of `datasets` lead.** *Recommended:* `stdata360 choose`; a click in `datasets` opens `choose`, which has a link to `describe`. The user then meets the easy way first. `describe` stays the same, as a reference and for do-files. Alternative: the links keep leading to `describe`; this leaves the hard way first.
2. **A limit on the "Download" link.** *Recommended:* it appears up to 200,000 rows (about 10 seconds). Above that, the screen asks for one more choice and still shows the command, which works as always. Alternative: no limit; one wrong click could then ask for 3 million rows.
3. **Faster commands.** *Recommended:* `stdata360 setup` also makes the compiled files, for a new and for an existing private Python. Every stdata360 command then takes about 0.7 seconds less. It costs about 70 MB more in stdata360's own folder (corrected on 27 Dec 2026: the first figure, 52 MB, left out Python's standard library; without that part the gain is 0.4 instead of 0.7 seconds). The user types `stdata360 setup` once after the update. It can be undone: without those files everything works as today. Alternative: leave it out, and each click keeps waiting for the same work.

## Rules between the files

The rules of the plans of steps 2 to 4 stay, except as said here. Code and tests use these as written.

**Command.** `stdata360 choose, agency(string) dataflow(string) [filters(string) start(string) end(string) column(string) keep(string) add letter(string) search(string)]`

- `filters()`, `start()` and `end()` mean what they mean in `get`, and go through the same checks.
- `column()` opens one column. `keep()` lists columns for which the user keeps all codes. `add` adds the next click to the column's codes instead of replacing them. `letter()` and `search()` shorten a long list. The links write these options; users seldom type them, except `search()`.
- `choose` and `get` accept shortened option names: `a`, `d`, `f`, `st`, `e`, and in `choose` also `c`, `k`, `l`; in `get` also `k` for `key`. `add`, `search` and `frame` stay whole. Full names always work, as before. Links need this; see "Length of links".
- `column()` and `keep()` accept only dimensions that `filters()` accepts. A column cannot be in both `filters()` and `keep()`, nor twice in `keep()`. `add`, `letter()` and `search()` need `column()`; `add` needs a column with a chosen code; `letter()` and `search()` do not go together. `letter()` takes one letter or `other`. Wrong or missing options stop with 198. What can only be judged with the dataset at hand stops with 8371: names and codes that do not fit it, and a column that stands twice in `keep()` or in both options.
- A code or name in `filters()` that is not safe for a link stops with 8371 and points to `get`: `choose` never drops or changes a choice in silence.
- Nothing is remembered between commands. Every link holds the whole state (choices, filters on other columns, kept columns, years), so an old link in the Results window still works, and nothing can become out of step.
- Returned: `r(N)` rows of the selection (missing when Data360 does not say), `r(filters)`, `r(command)`, and the usual `r(agency)`, `r(dataflow)`, `r(endpoint)`, `r(version)`, `r(pyxcore_version)`, `r(python_version)`. No frame is made.

**Request and result.** New mode `choose`: `endpoint`, `agency`, `dataflow`, `filters`, `start`, `end`, `column`, `keep`, `add`, `letter`, `search`, `view` (`screen` or `dialog`), `action` and `code` (both only for the dialog). Empty means absent; `add` is empty or `1`; `keep` is separated by spaces. The result gives `message_lines`, `rows` (empty when not known), `filters` (what was chosen, not the "only option" codes) and `command` (empty when there is none). No data file. A result that lacks one of these stops with 8373.

**Steps in Python.** One client, always closed; only the public `get_schema` and `get_availability`.

1. Read the structure; check the names; ask for availability with the choices and years.
2. Check the answer with the same function as `describe`. With choices, one thing changes: a count of zero means "nothing for this selection", not "no data in the dataset". `describe` keeps its question as it is, without extra arguments.
3. The state of each dimension that `filters()` accepts: *chosen* (in `filters()`), *kept* (in `keep()`), *only option* (one code left, and that code can go into `filters()`), or *open*. All codes in the answer count, also those outside the official list: a good code beside an unlisted one is not the only option, because the command would lose rows. "Only option" is worked out again at each click and never written into `filters()` of a link.
4. The open column is `column()`, or else the first open one in the order of the key. When none is open, no list is shown, only the table and what follows it. When the selection has no rows, a list is shown only for a column that is already chosen and was opened with "change" or "add another": its second question can still find codes with data, and this is the way out.
5. Its list holds the codes that still have data with all OTHER choices. For a column that is already chosen, this needs a second question without that column. The number of rows always comes from the first question.
6. The command holds the chosen codes and the "only option" codes, in key order; then filters on measures and attributes that the user typed; then the years. It never holds `<code>`. When nothing is chosen because every column is kept, it holds `key(*)`, as `get` needs one of the two.

**What each link writes.** All keep the choices, the filters on other columns, the kept columns and the years, except as said:

| Link | Result |
|---|---|
| a code | that code becomes the only choice of the column (with `add`: one more); the column is no longer kept; `column()`, `add`, `letter()`, `search()` go away, so the next open column opens |
| keep all of them | the column leaves `filters()` and enters `keep()`; the rest as above |
| choose, change | `column()`; the column leaves `keep()`; its choice stays until another code is clicked |
| add another | as "change", with `add`; beside every chosen column. The list leaves out what is already chosen; when no other code has data, the screen says so and offers the way back |
| a letter | `letter()`; `column()` and `add` stay |
| remove (years; filter on a measure or attribute) | only that goes away. A `search()` text with characters that are not safe in a link goes too; it only shortens the list, it is no choice |
| Start again, describe | only agency and dataset stay |

**What is shown**, from top to bottom:

- The open column: its name, how many codes still have data, and one code per line as a link with its name. The total (`_T`) comes first, then by name. Then "keep all of them".
- More than 40 codes: the first letters as links, as many per line as the length allows. Codes without a name, or whose name starts with no letter from A to Z, are under "other"; a letter with an accent counts as its plain letter. Then the complete `choose` command with `search(words)`, holding all choices made so far; `search()` looks in codes and names and ignores capital letters and accents. At most 300 codes; then one line says how many are left.
- The table of all dimensions: the chosen names and codes with "change" and "add another"; "only option"; "all N" with "choose"; or "N options" with "choose". Columns without a list of codes say that everything comes back.
- The years asked for, with "remove"; the years with data in this selection; and how to add `start()` and `end()`. Filters on measures and attributes, with "remove" and the remark that Data360 does not say which of their codes hold data.
- "This selection has N rows.", then the links "Download" and "Start again", then a link to `describe`.
- The command in full, in a form that works when copied: on one line when it fits in 76 columns, else broken between options or codes with ` ///`, for a do-file or a selection in an editor. The same form holds for every command printed to be typed. (`///` does not work in Stata's Command window; there the links and the dialog do the work.)
- Without clicks: one line with the next `choose` command to type, with `<code>` in the place of the code. `<code>` left in is refused, as in `get`. This is how `choose` works in Positron.

**Other rules.**

- A selection without rows: no "Download"; the text says so and offers "change", "remove" for the years, and "Start again". A chosen code that has no data while others do is named; when the whole selection has no rows, no single code is blamed.
- Data360 does not say which codes hold data (404): one clear sentence, a link to `describe` and its command to type, code 0, `r(N)` missing.
- "Download" follows decision 2 and runs exactly the command that is shown, so its frame is the next `data360_1`, `data360_2`. (In the link, option names may be shortened; the request is the same.) When the number of rows is not known there is no "Download". The number is the one of the moment the screen was made; `get` still answers for itself, and a second click makes a second frame, as a command typed twice does. It is the only link of the package that downloads. It always stands on the same line as the number of rows.
- Texts and links follow step 4: every text from the service passes through `screen()`; a link needs safe parts. A code that is unsafe or outside the official list is shown as text, with the reason, and never enters a command.
- Length of links: the command in a link has at most 253 bytes. If the full command is longer, the link uses the shortened option names. If that is still longer (many codes in one column), there is no link: the code is shown as text, and one line says why, gives the "without clicks" command (when no column is open: the complete `choose` command of this screen, and how `column()` and `add` change it) and names `db stdata360`, which has no such limit. Links on one printed line share a second limit: add up each command's bytes plus 10; the sum stays at 750 or less, and further links go on the next line. Text without links has no limit. The value of one option has at most 5,000 bytes, as in `get`; a choice that would pass it is refused.

**Dialog** (`stdata360.dlg`, new file in `stdata360.pkg`).

- Agency (starts with `WB.DEC`) and "List datasets"; the dataset; left, the columns with their state; right, the codes of the selected column; "Choose", "Add", "Keep all" and "Start again"; the number of rows; years and frame name; the buttons Download, Copy (puts the command on the clipboard) and Cancel. Help opens the help file.
- It holds no rule about data. Each action runs the mode `choose` with `view=dialog` through one internal subcommand, `stdata360 dialog_fill`, which puts the answer in the lists. The help file does not present that subcommand as a command.
- What was chosen lives in the open dialog and goes when it closes: dataset, `filters`, `keep`, open column, years. `dialog_fill` receives them as options, with the names of `choose`, plus `action()` (empty, `pick`, `add` or `keep`) and `code()`. Without `dataflow()` it lists the datasets. Python works out the new state with the same function that writes the links.
- The answer for the dialog holds the new state, the number of rows, the command, whether Download is allowed, then one record per column (name, text, state) and one per code (code, text, whether it can be chosen). It is read and checked completely before any list changes.
- Names in lists follow the rule in the table of probes. A text longer than 2,000 bytes is cut between two characters, on screen only.
- Another agency empties the dataset and the choices. Years that were edited but not yet asked for: Download and Copy first ask again, show the new number of rows and wait for a second press. So a command never leaves the dialog with a number that belongs to another selection.
- No list ever starts on a real code or column that the user did not click: each starts with a line such as "Choose a code", which can be selected but sends nothing. Otherwise an impatient second press of "Choose" would take the next column's first code. This line also lets the user click the last column again to change it.
- No button stays silent: when it cannot act, a box says why, also when Stata itself is busy with something else. After a change of years, the first press of Download or Copy says that the numbers are new and to press again.
- Download shows its command in the Results window, as Stata's own dialogs do, and then the dialog says how many rows came and in which frame.
- A dataset stands in the list once; the dialog, like `choose`, opens its latest version.
- One action at a time: while an answer is on its way, other clicks do nothing. If a request fails, or the user presses Break, the dialog is free again before a box says so, the message is in the Results window, and the lists stay as they were.
- The limit of decision 2 also holds for its Download button: above it, a box asks for one more choice; Copy still works.
- Its window opens with `db stdata360` and through a link in the help file. Where Stata has no windows of its own, the help file points to `choose`.

**Setup** (decision 3). After the libraries are installed and checked, setup compiles them, inside its own folder only, and adds a fourth line, `compiled=checked-hash`, to the ready file. "Checked-hash" files are checked by content, so they stay valid when dates change or the folder moves (tested). The other three lines stay, so 0.6.0 and 0.7.0 read each other's file. An existing private Python that matches but lacks that line gets only this step; the message then says what was done instead of "Nothing was changed". The status file says `compiled=made`, `present` or `failed`; `status` keeps its words. If compiling fails, setup still succeeds, because everything works without it; the log says so, the line is not written, and the next setup tries again. If the library folder leads out of setup's own folder, nothing is compiled.

## Check of the plan, 26 Dec 2026

An independent review before any code (Codex Astra; report in `~/temp/stdata360-step5a/review/report.md`) found 17 serious points. The coordinator repeated the ones about link length, years, names, Positron and the tests' library folder; all were true. The rules above include them. Not taken, with the reason:

- An expected number of rows inside the command: a do-file would stop working whenever Data360 adds a year. The link exists only for up to 200,000 rows of exactly that command.
- A limit on rows and a second count inside `get`: `get` stays as it is; the live tests compare the numbers.
- Comparing the two answers for a changed column: the second one only fills the list, and each is checked by itself.

Corrected while building step 1, after the first walk through `DF_WDI_LABOR`:

- "No printed line above 900 bytes" was a guess at the cause of raw links. The real limit is on the commands of all links on one screen row (table of probes; files in `~/temp/stdata360-step5a/verify/raw`).
- "add another" was to appear only where another code has data. The first answer cannot say that for a chosen column; it would take one more question per column at every click. It now stands beside every chosen column, and the next screen says when there is nothing to add.
- The independent review of step 1 (Claude Opus; report in `~/temp/stdata360-step5a/review-choose/report.md`) found no wrong rows or codes, and four weak rules, corrected above: no way out of a selection without rows; commands wrapped by Stata stop with an error when copied; no `choose` command when links are too long and no column is open; a hint for `search()` that left out the earlier choices.
- The independent review of step 2 (Claude Opus; report in `~/temp/stdata360-step5a/review-dialog/report.md`) found the same rows and commands as `choose` in 48,000 states, and a dialog that could stop answering or stay silent. The rules on the first line of each list, on silent buttons, on the command of Download and on versions come from it.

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
- **Tests**: `unittest` on the handoff file; first change `availability()` to accept choices, and run all old tests unedited; only then add the mode. Take the links of `datasets` out of `describe_link()`, which `describe` keeps
- **Acceptance criteria**: every rule above has a test that fails when the rule is removed; old tests change only in the version, the menu text, the count of subcommands and the links of `datasets`; every step of a path of clicks in `DF_WDI_LABOR` (ten columns, one code each, with years) has working links

### 2. The dialog

- **Requirements**: R4, R5, R6, R7
- **Files**: `stdata360.dlg`, `stdata360.ado`, `stdata360_handoff.py` (view `dialog`), `stdata360.pkg`, `tests/`; the old tests that count three installed files (`test_stdata360_handoff.py`, `pilot_install.do`, `pilot_common.do`) now count four
- **Details**: a test drives the dialog's own programs in a Stata window that the test opens and closes, with the stand-in client. What can run in batch mode (the filling of the lists) is also tested there.
- **Acceptance criteria**: the dialog's command equals that of `choose` for the same choices; the special names arrive unchanged; a failed request leaves the lists as they were

### 3. Setup with compiled files

- **Requirements**: R9
- **Files**: `stdata360_setup.sh`, its copy in `stdata360.ado`, `tests/test_stdata360_setup.py`, `tests/pilot_setup.do`, `tests/pilot_setup_live.do`, `tests/run_pilot_checks.py`
- **Details**: today the stand-in private Python of the tests links to the libraries of the project's own `.venv`. Give the setup tests a copy first, or the tests would write into it
- **Acceptance criteria**: a new and an existing private Python both get the files; a second setup changes nothing; start time measured before and after

## Phase 2: Tests, documents and proof

### 4. Stata tests

- **Requirements**: R1, R2, R3, R5, R6, R7, R8
- **Files**: `tests/pilot_choose_offline.do`, `tests/pilot_choose_live.do`, `tests/pilot_stubs.py`, `tests/pilot_child.py`, `tests/run_pilot_checks.py`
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
| In Positron neither links nor dialogs work: its extension shows plain text | The line "without clicks" on every screen; the help file says so. Real links there need a change in that extension, which is outside this package |

## Out of Scope

- Listing all agencies (py-xcore issue 60); production service; Windows
- A list of agencies in the dialog; labels in downloaded data
- Changes to py-xcore

## Completion Contract

### Outcome

On a Mac, a user finds and downloads a series with clicks only, in Stata's Results window or in a dialog box, or in Positron by typing the command each screen shows, and keeps a command for the do-file.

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
| V8 | The owner's test: links and dialog in Stata, the "without clicks" commands in Positron | the owner's message, recorded on the pull request | yes |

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
