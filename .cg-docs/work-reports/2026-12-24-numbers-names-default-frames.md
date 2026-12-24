# Work report: numbers as numbers, data chosen by name, default frame names (step 3)

- Plan: `.cg-docs/plans/2026-12-24-numbers-names-default-frames.md`. Deviation policy: `ask`; asked once (D1).
- Branch: `feat/numbers-names-default-frames`. ClickUp: `1gar0bkq2jj`, `1gar0bkq2jk`, `1gar0bkpax5`. Version 0.5.0.
- Way of working: one coordinating session wrote the plan and the instructions, judged the results and fixed the review's findings. Separate helpers challenged the plan, wrote the code, the Stata tests and the documents, reviewed the result and ran the checks.
- Run folders (local, temporary): `~/temp/stdata360-step3/`.

## Run: 2026-12-24

### Completed steps

- Steps 1 and 2 (package): the Python program reads the filters, decides the kind of each column and writes numbers as numbers. `get` has the options `filters()` and `end()`; `start()` and `frame()` are optional; frames without a name are `data360_1`, `data360_2`, and so on.
- Step 3 (Stata tests): the stand-in client also returns a structure with roles and code lists. The live tests compare Kenya by key and by name, and `TN1:MILLED_RICE`, with the library's own tables.
- Step 4 (documents): README, help file, package description and project notes.
- Step 5: evidence below; the pull request carries the full run on its final commit.

### Decisions

- The nine decisions of the plan: accepted by the owner on 24 Dec 2026, as recommended.
- D1. `filters()` accepts only columns with a list of codes. Why: py-xcore checks codes only against such a list. On `TN1:MILLED_RICE`, where `SOURCE` has no list, forgetting the `=` after `REF_AREA` returned 25 areas instead of 1 and said nothing. The plan accepted every column; the owner approved the change after seeing this.
- Two notes to py-xcore: issue 61 (a key with filters is accepted and the filters are ignored) and issue 62 (`Float` structures lose digits).

### Review

Before the code, a fresh reviewer checked the plan: 13 findings, 6 of them serious, all included in the plan.

After the code and tests, another fresh reviewer: no serious or medium finding, three small ones, all closed.

1. The columns without a list of codes (D1).
2. Four checks of the result and message files could be removed without a test failing. Four new scenarios catch this.
3. No test had columns named `v2` and `v1`, the program's own temporary names. One does now.

A copy of the package without these checks fails in exactly the new tests.

Known effect of an approved rule: a whole number that a `double` cannot hold exactly, such as `1e23`, keeps its measure as text, with a note. No such value was seen in the live data.

### Evidence

| ID | Result | Evidence |
|----|--------|----------|
| V1 | passed | 162 Python tests |
| V2 | passed | the nine offline Stata cases, 0 failures (`part4/suite`) |
| V3 | passed | live, equal to the library's own tables: Kenya by key and by name, 36 rows by 12 columns each; Kenya 2015 to 2020, 6 by 12; `TN1:MILLED_RICE`, 97 by 6. Live setup passed |
| V4 | passed | 17 deliberate errors, one per copy of the package: all caught, ten by the Python tests and seven by the Stata tests |
| V5 | passed | independent review, no open finding |
| V6 | on the pull request | full run installed from GitHub at the final commit, posted as the commit status `local/pilot-checks` |
| V7 | before the merge | The owner's test in Stata from the Dock and in Positron; the result is recorded on the pull request |

### Constraints

C1 to C4 hold: the review, and the runner's checks after each case (real private Python and `.venv` unchanged). C5: written for Stata 16, run only on StataNow 19.5.

### Not done

- Windows (step 5 of the roadmap).
- Dates for quarters and months: such periods stay text.
