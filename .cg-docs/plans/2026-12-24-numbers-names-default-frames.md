---
date: 2026-12-24
title: "Step 3: numbers as numbers, data chosen by name, default frame names"
status: completed
completed-phases: [1, 2]
scope: "Standard"
brainstorm: null
language: "both"
estimated-effort: "medium"
deviation-policy: "ask"
artifact-schema-version: 1
phases: 2
tags: [stata, python, py-xcore, numeric-values, filters, frames]
---

# Plan: Step 3: numbers as numbers, data chosen by name, default frame names

## Objective

This command makes a frame called `data360_1`:

```stata
stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
    filters(REF_AREA=KEN INDICATOR=POP SEX=_T AGE=_T URBANIZATION=_T UNIT_MEASURE=PS FREQ=A) ///
    start(2015) end(2020)
```

In it, the values and the years are numbers and missing values are missing. ClickUp 1gar0bkq2jj, 1gar0bkq2jk and 1gar0bkpax5; version 0.5.0.

## Context

**Root causes.**

- *Numbers.* Version 0.4.0 copies complete text columns only, so it refuses every dataset whose values arrive as numbers or with a gap (code 8367). The declared type cannot settle which columns are numbers: two of the datasets declare their values as text. But every dataset also declares the **role** of each column: a *dimension* identifies the series (country, sex), a *measure* is the value, an *attribute* describes it (unit, status). The role answers the question; the look of the text does not.
- *Names.* `get` passes only a key and a start year, although py-xcore already accepts names (`filters`) and an end year.
- *Frame.* `frame()` is required because the pilot had no rule for a default name.

**What changes in the design.** The three parts meet in one request and one result file, so they are built together. Step 2 left the data file (`.dta`) able to hold numbers and missing values; nothing else in the way the program is started changes.

**Probes on 24 Dec 2026** (test service, py-xcore 0.9.0, StataNow 19.5; files in `~/temp/stdata360-step3/probes`). The service lists nine datasets. Eight have a readable structure and five of those have data.

| Question | Result | Consequence |
|---|---|---|
| Do all datasets mark their values as measures? | Yes, all eight. Nine measure columns: four declared as text, two as decimal, three as `Float`. No measure has a code list. | Use the role. |
| Are there codes that look like numbers? | Yes: `UNIT_MULT` (0, 6), `DECIMALS` (2), `TIME_FORMAT` (602). All are attributes with a code list. | They stay text without any special rule. |
| Are the text measures really numbers? | In the rows checked, yes: all 11,805 of `DF_WDI_LABOR` and the first 100,000 of `DF_WDI_POPULATION`, of which 3,318 are blank. | A blank is a missing value. |
| Does py-xcore change a value? | Yes, when the structure declares `Float`, which means about 7 digits. In `DF_PIP`, 96,051 of the first 100,000 values differ from the text the service sent, by at most 0.000006 percent (0.5009 becomes 0.50089997). | Decision 7. |
| Do filters give the same table as the key? | Yes, for Kenya: same rows, order and cells. | `filters()` can replace `key()`. |
| Key and filters together? | **The service ignores the filters and says nothing.** Key `KEN.POP` with filter `SEX=F` returned both sexes; with `REF_AREA=COL` it returned Kenya. | Never send both (decision 5). |
| Wrong name or code in a filter? | py-xcore refuses before asking for data. For a name it lists the right ones; for a code it names the column and the code. | The messages of step 1 work. |
| `start` after `end`, or not a year? | The service answers 400, already code 8371. | Only the message text changes. |
| Does Stata receive numbers as written? | Yes: decimal numbers as `double`, `Float` as `float`, years as `int`, gaps as `.`, also in a column that is all missing. | No change after `append`. |
| What if a name is left out of the filters? | Every category of that column comes back. Kenya with `INDICATOR=POP SEX=_T` only gives 84 rows for six years, for several ages, areas and units; with all seven names, 6 rows. | The documents say it and use all seven names. |
| Do operators work in a filter? | `SEX=ne:BAD` returned every category: py-xcore does not check a code that starts with an operator. | Refuse them (rules below). |
| Can `append` change a number? | Yes, in a `float` column: values below about -1.7e38 became missing and values closer to zero than about 5.9e-39 became zero, with no error. `use` keeps them. As `double` they arrive right. | Widen such a column to `double`. |
| Can `confirm new frame` promise a frame? | No. With 100 frames it says yes, and `frame create` then fails with 123. | Make the temporary frame before the download. |
| Does Stata's `syntax` keep `filters(REF_AREA=KEN COL, SEX=F)` as typed? | Yes, also over several lines. | Python can read the list. |

## Decisions

The owner approved every recommendation below on 24 Dec 2026. The alternatives stay here for the record.

1. **Which columns become numbers.** *Recommended:* the measures, by the role the dataset declares, plus any column that py-xcore itself delivers as a number. All other columns stay text, whatever they look like. Alternative: turn into numbers every column that looks like numbers. That treats the symptom: `UNIT_MULT` would become a number, and a column could change type between two downloads.
2. **Years.** *Recommended:* `TIME_PERIOD` becomes a number when every period in the table is a four-digit year; with quarters or months it stays text. So `if TIME_PERIOD >= 2015` and `xtset` work at once. The cost: the type depends on the frequency of the data. Alternative: always text, and the user converts it.
3. **A value that is not a number** inside a measure, such as `<0.1` or `n/a`. None was seen. *Recommended:* the whole column stays text, and a note says which column and shows the first such value. Nothing becomes missing in silence. Alternative: stop with 8367 and give no data.
4. **How to choose by name.** *Recommended:* one option, `filters(REF_AREA=KEN COL SEX=F)`: name, equals sign, one or more codes. Names and codes are the dataset's own, exactly as written there. Alternative: one option for each name, such as `ref_area(KEN) sex(F)`. It looks more like Stata, but names can collide with the command's own options (one dataset has a column called `version`), and a typing error in an option would be read as a name. A `country()` option is not proposed: the column is `REF_AREA` in most datasets and `refAreaCode` in another, and stdata360 holds no rule about Data360's names.
5. **Key or filters: exactly one.** *Recommended:* both together stop with 198, because the service ignores the filters. Neither also stops with 198, because the request would be the complete dataset, and large downloads are a later step. `key(*)` still asks for the complete dataset, as in 0.4.0, for a user who wants that on purpose. `start()` and `end()` are both optional.
6. **Default frame name.** *Recommended:* `data360_1`, `data360_2`, ...: the lowest number not in use. `r(frame)` holds the name, for do-files. Alternative: always one more than the highest number; a dropped frame's number would not come back.
7. **`Float` values.** *Recommended:* store exactly the number py-xcore delivers, as a Stata `float`, and say in the help file that such a dataset carries about 7 digits. The cause is in the dataset's structure at Data360, not here. Rounding the number back inside stdata360 would hide the cause.
8. **Tell the py-xcore developer.** *Recommended:* two issues on GitHub: a key with filters is accepted although the filters are ignored; and `Float` structures lose digits (ask the structure owners for `Double`). The coordinator writes the texts; nothing is posted without the owner's OK. Step 3 does not wait for them.
9. **One pull request for the three tasks,** as in step 1. They change the same files and the same request, and the owner tests once. Alternative: three pull requests, with three full checks and three tests.

## Rules between the files

The rules of the step 2 plan stay, except for these changes. Code and tests use them as written.

**Request.** For `get`, the names after the four `tested_` ones are, in this order: `endpoint`, `agency`, `dataflow`, `key`, `filters`, `start`, `end`. An empty value means "not given", and the program then passes `None` to py-xcore. An empty option, such as `start()`, counts as not given.

**Filters.** Stata passes the text as typed; Python reads it.

- Commas count as spaces. Spaces around `=` are allowed. The word before each `=` is a name; the words up to the next name are its codes.
- Refused with `request_refused` (8371), before any contact with the service: nothing but spaces and commas, text before the first name, a name with no code, a name given twice, two `=` in a row, a double quote inside, and a code with a colon (the operators, such as `ne:`, which skip py-xcore's check of codes). The message shows an example.
- `TIME_PERIOD` is refused by py-xcore; the message points to `start()` and `end()`.
- Only columns with a list of codes (`enumeration` is a `Codelist`) are accepted; any other column is refused with 8371, and the message also mentions a forgotten `=`. py-xcore checks codes only against such a list. The check runs on the structure that comes with the data. *Changed on 24 Dec 2026, approved by the owner.* The first rule accepted every column. The independent review found the gap, and a live test on `TN1:MILLED_RICE` confirmed it: `SOURCE` has no list, and forgetting the `=` after `REF_AREA` returned 25 areas instead of 1.
- Stata removes one pair of outer quotes and joins continued lines before Python sees the text. `r(filters)` holds that text.
- Codes go to py-xcore as a list, in the order typed. Names and codes are not changed.

**Kinds of columns.** Python decides the kind of each column, in the order of the table that py-xcore returns. Each column keeps its original type until its kind is decided; today's `read_table()` drops it.

| Case, first match wins | Kind |
|---|---|
| The column has a code list (`enumeration` or `enum_ref`) and arrives as text | `str<width>` |
| It has a code list and arrives as a number | refused with 8367: a leading zero may already be lost |
| py-xcore delivers `float32` | `float`; the whole column `double` if a value that is not zero lies outside the range from 2^-127 to (2-2^-23) x 2^126, on either side of zero |
| py-xcore delivers `float64` | `double` |
| py-xcore delivers whole numbers | `double`; refused with 8367 if one is not exact in a `double` |
| It is a measure, arrives as text, has at least one value, and every value that is not blank is a number | `double` |
| It is `TIME_PERIOD`, has at least one value, and every value that is not blank has exactly four digits | `int` |
| Any other text | `str<width>` |
| Anything else (dates, true/false, mixed) | refused with 8367, as today |

- *A number* is plain text with digits 0 to 9 only: optional sign, digits with at most one point (`.5` and `1.` count), optional exponent. No spaces, no thousands separator, no `NaN` or `Inf`. A whole value must be exact in a `double`, also when written with an exponent (above 9,007,199,254,740,992 it may not be). Any other text is not a number, so decision 3 applies.
- *Limits of a `double`:* a value that is not zero must have a size between 2.3e-308 and 8.9e307. Outside, text is not a number, and a number from py-xcore is refused with 8367.
- A decimal number is stored as the nearest `double`, as `destring` and Python do. A `double` holds about 16 digits. Digits that py-xcore has already dropped cannot come back.
- *Blank* means null or empty text; a text of spaces is not blank. A blank is `.` in a number column and `""` in a text column. A missing cell in a text column is no longer refused. A text column with only blanks is `str1`.
- `NaN` in a number column from py-xcore is missing. Pandas does not count it as missing in these columns, so it needs its own check.
- Text cells are written as plain Python text, with nulls already replaced by `""`. Otherwise pandas writes the word `<NA>`.
- Years are written with pandas' `Int16`, which keeps gaps and gives `int`.
- The roles come from `result.structure`, matched by exact name. A structure may name columns that the table lacks. A text column that the structure does not name stays text; a number column that it does not name, or a result with no usable structure, is refused with 8367.

**Result.** `width_1`, ... becomes `type_1`, ... with one of `str1` to `str2045`, `int`, `float`, `double`. New key `text_measures`: the names of the measures that stayed text under decision 3, separated by spaces, or empty. A measure with no value at all is not listed. For each such column the message file holds one line, with the first value that is not a number, escaped as in step 2; otherwise that file is empty. Stata checks that every name in the list is a column, once each and in table order. A malformed result gives 8373; a copy that differs from the result gives 8367.

**In Stata.** The type of every column must equal the promised one, or 8367. `double` columns get the format `%16.0g`, so that a population of 8,045,311,447 is not shown as 8.045e+09. This format shows about 16 digits; it never changes the stored value. Text columns keep today's rule; `int` and `float` keep Stata's own format. New results: `r(filters)`, `r(end)`, `r(text_measures)`.

## Independent review of this plan

Done on 24 Dec 2026 by a fresh Codex Astra at high effort: 13 findings, 6 of them serious. The coordinator repeated five of the six serious ones, and the one about the number of frames, and all were true; the sixth (a code list given only by `enum_ref`) rests on the reviewer's test with a made-up structure. All are in the rules above, with two changes: a request for the complete dataset with `key(*)` is documented, not refused, because the user asks for it on purpose; and spaces around a frame name are removed, not refused. Report: `~/temp/stdata360-step3/part1/report.md`.

## Requirements

| ID | Requirement | Source |
|----|-------------|--------|
| R1 | Kenya population and `TN1:MILLED_RICE` load, with numbers as numbers and missing values as missing | ClickUp 1gar0bkq2jj |
| R2 | Codes that look like numbers stay text, as written | ClickUp 1gar0bkq2jj; decision 1 |
| R3 | No value changes in the copy, beyond the nearest `double` for a decimal text, and none becomes missing in silence | ClickUp 1gar0bkq2jj; decision 3 |
| R4 | The Kenya download by name gives the same frame as by key | ClickUp 1gar0bkq2jk |
| R5 | A wrong name or code gives the clear message of step 1 | ClickUp 1gar0bkq2jk |
| R6 | `start()` and `end()` are optional; `key()` still works | ClickUp 1gar0bkq2jk |
| R7 | A key and filters are never sent together | Probe; decision 5 |
| R8 | Without `frame()`, the next free default name is used, shown and returned; no frame is overwritten | ClickUp 1gar0bkpax5 |
| R9 | A failure leaves no frame, and data, frames and settings unchanged | Today's rule |
| R10 | The help file and README describe all this, and what changes for a do-file written for 0.4.0 | Project practice |

## Phase 1: Package code

### 1. Numbers and filters in the Python program

- **Requirements**: R1, R2, R3, R5, R6, R7
- **Files**: `stdata360_handoff.py`, `tests/test_stdata360_handoff.py`
- **Details**:
  - A small function reads the filters text into names and lists of codes, as the rules say.
  - `download()` passes key or filters, start and end, with `None` for what is not given, and returns the whole result, not only `.data`. If both a key and filters arrive, or neither, it stops before it makes a client: Stata has already refused that.
  - `check_table()` decides the kind of each column and builds its final values; `write_table()` writes each column with the exact pandas type for its kind. Pandas must not choose a type by itself.
  - Keep every check of today on names and text (zero byte, invalid Unicode, 2,045 bytes).
  - Messages name the options that now exist: `key()` or `filters()`, `start()` and `end()`. A refused name also says that names must match exactly, with capital letters.
- **Test Scenarios**: every row of the table of kinds; blank, missing, all-blank and mixed columns, with the same Arrow types that py-xcore returns; the limits of `float` and `double`, both signs; `NaN` next to null; a code list given only by `enum_ref`; `007`, `1e5`, `.5`, `1,000`, ` 1`, Arabic digits, `NaN`, `1e400`, `1e-400`, 9007199254740993; a measure with a code list; `TIME_PERIOD` with `2020-Q1`; codes `01` and `602` in an attribute; each refused filters text.
- **Tests**: `.venv/bin/python -B -m unittest tests.test_stdata360_handoff`
- **Acceptance criteria**: each rule above has a test that fails when the rule is removed.

### 2. Options, copy and default name in Stata

- **Requirements**: R1, R3, R4, R6, R7, R8, R9
- **Files**: `stdata360.ado`; the version in `stdata360.sthlp`, `stdata360.pkg` and `stdata360_handoff.py`
- **Details**:
  - `syntax`: `agency()` and `dataflow()` required; `key()`, `filters()`, `start()`, `end()`, `frame()` optional. Then the rule of decision 5, with a message for each case. The checks for UTF-8 and 5,000 bytes also cover `filters()` and `end()`.
  - Without `frame()`: the first `data360_<number>` for which `confirm new frame` does not give 110. Any other error stops. A failed download uses up no number.
  - Make the temporary frame before the program starts, and reuse it for the copy. If Stata has no room for another frame, stop with 8367 and say so, before any download. The rename stays the last act.
  - Remove spaces around a name in `frame()` before the checks. Today `frame(" __x ")` passes the check for two underscores.
  - `stdata360_result` reads `type_` and `text_measures` with the same strict checks as today. The copy checks each type and sets the formats.
  - After success, print the note of decision 3 when there is one.
- **Test Scenarios**: step 3.
- **Tests**: step 3
- **Acceptance criteria**: R9 holds for every new failure.

## Phase 2: Tests, documents and proof

### 3. Stata tests

- **Requirements**: R1 to R9
- **Files**: `tests/pilot_*.do`, `tests/pilot_stubs.py`, `tests/pilot_child.py`, `tests/run_pilot_checks.py`, `tests/data360_reference.py`, `tests/test_data360_reference.py`
- **Details**:
  - The stand-in client also returns a structure with roles and code lists, built from the real pysdmx classes, and records `filters` and `end_period`.
  - Frames are compared cell by cell, now with numbers: equal value and equal storage type, and missing only where the source is missing. The expected numbers are computed apart from the package's code. The tests read numbers with Stata itself: Stata's Python tools show a missing value as a very large number.
  - Default names: two in a row; a number in use; a free number between two used ones; a failed download; a name given by the user; no room for another frame.
  - Live: Kenya by key and by filters, each equal to the reference and to each other; `TN1:MILLED_RICE` (97 rows, three missing values on 24 Dec 2026) equal to the library's own table saved minutes before; a wrong name and a wrong code; a range with `end()`, checked for all seven names and both years.
  - The reference program saves one record for each live case: the request, the raw cells with their types, and nulls apart from empty text. Its age, environment and file checks stay.
  - Scenarios that change meaning: `number_column` and `missing_cell` now succeed; no `start()` and no `frame()` are now valid; `fixture_beyond_double` (123.0000000000000001) now equals 123, so the test needs a value that really differs; `pilot_boundary.do` checks a wrong type as well as a wrong width, also `float` against `double`. The version number and the messages also change in the hosted, break, check, guidance, install and Python tests.
- **Tests**: `.dispatch/step2/run_suite.sh`, copied to `.dispatch/step3/`; its cases already run side by side
- **Acceptance criteria**: all cases pass; no old scenario disappears without a line in the report.

### 4. Documents

- **Requirements**: R10
- **Files**: `README.md`, `stdata360.sthlp`, `compound-gpid.md`, `compound-gpid.context.md`
- **Details**: the new options with the Kenya example by name first, with all seven names and why; `key(*)` and its size; the rule for numbers, years and missing values; `Float` and 7 digits; the default names; updated text for 198, 8367, 8371 and 8372; the new results. An update note: `OBS_VALUE` and yearly `TIME_PERIOD` are numbers now, so a line such as `keep if TIME_PERIOD == "2020"` stops with a type error, and `destring` is no longer needed. Remove "text only". Until step 4 lists names and codes, say that a wrong name in `filters()` shows the right ones.
- **Tests**: version test; every option and `r()` result in the ado-file appears in the help file; a search for "as text" and "destring"
- **Acceptance criteria**: no sentence describes the old behaviour, except in the update note.

### 5. Review and full check

- **Requirements**: all
- **Files**: none, except fixes; closing records in `.cg-docs/` and `roadmap.json` before the final check
- **Details**: an independent review of the change; deliberate errors in a copy, to see that the tests catch them, among them: treat an attribute as a measure, turn a bad value into missing, send key and filters together, let an operator through, skip the widening of `float`, skip the type check, reuse a frame name; the full run on the exact pull request commit, installed from GitHub.
- **Acceptance criteria**: the verification surface below, then the owner's test. No merge before the owner says so.

## Testing Strategy

Python tests for each rule; Stata tests in batch mode with a stand-in client and no network; live downloads compared with the library's own table saved minutes before. Tests never touch `~/.local/share/stdata360` or the permanent Python setting.

## Documentation Checklist

- [x] README and help file: options, numbers, defaults, codes, results, update note
- [x] Comments at the top of `stdata360.ado` and `stdata360_handoff.py`
- [x] Version 0.5.0 in its four places
- [x] `compound-gpid.md` current focus; context file; roadmap; execution report

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| A value changes or goes missing with no error | Strict rule for a number; the whole column stays text otherwise; exact comparison with the library's table; deliberate errors |
| A code loses its leading zero | Only measures are converted from text; tests with `01` and `602` |
| Filters ignored or widened without notice | Never sent with a key; operators and empty lists refused; a live test checks that each filter took effect |
| The type of `TIME_PERIOD` differs between downloads | Documented; it depends only on the periods in the data |
| Do-files written for 0.4.0 stop at a text comparison | Update note; few users so far |
| A dataset declares roles in another way | The column stays text, never a wrong number |

## Out of Scope

- Listing datasets, names and codes (step 4)
- Labels, units, source, and attributes with one value for the whole dataset, which py-xcore keeps outside the table (such as `EST_METHOD` for the population data)
- Dates for quarters and months; large downloads and progress; Windows
- Changes to py-xcore or to Data360's structures

## Completion Contract

### Outcome

On a Mac, a user downloads data by name or by key, with optional years and an optional frame name, and can compute with the values at once.

### Verification Surface

| ID | Evidence Required | Command/Artifact | Required |
|----|-------------------|------------------|----------|
| V1 | Python tests pass | `unittest` on the three test files | yes |
| V2 | All offline Stata cases pass | `run_pilot_checks.py` | yes |
| V3 | Live: Kenya by key and by name, and `TN1:MILLED_RICE`, equal the library's tables | case `get-live` | yes |
| V4 | Deliberate errors are caught | list in the execution report | yes |
| V5 | Independent review has no open finding | review report | yes |
| V6 | V1 to V3 and the live setup on the exact pull request commit, installed from GitHub | commit status and comment | yes |
| V7 | The owner's test: Stata from the Dock, and Positron | The owner's message, recorded on the pull request | yes |

### Constraints

| ID | Constraint | Check |
|----|------------|-------|
| C1 | Only py-xcore contacts Data360, through its public interface | review |
| C2 | No list of Data360 names or codes in the package; `TIME_PERIOD` is the SDMX standard's own name | review |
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

- A frame differs from the library's table and the cause is not in stdata360
- A change to py-xcore would be needed
- The test service is down during the live checks
