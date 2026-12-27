# Work report: guided choice of data (step 4b)

- Plan: `.cg-docs/plans/2026-12-26-guided-choice.md`. Deviation policy: `ask`; no decision of the owner changed.
- Branch: `feat/guided-choice`. ClickUp: `1gar0bkq4bh`. Version 0.7.0.
- Way of working: one coordinating session wrote the plan and the instructions, judged the results and made the commits. Separate helpers challenged the plan, wrote the code, the tests and the documents, reviewed each part and ran the checks.
- Run folders (local, temporary): `~/temp/stdata360-step5a/`.

## Run: 2026-12-26 to 2026-12-27

### Completed steps

- Plan check: 17 serious findings, handled in the plan before any code.
- `stdata360 choose`: a path of links, one column at a time, with the number of rows at every step. Only Download starts a download.
- `db stdata360`: the same choices in a dialog box, from the same Python code.
- `stdata360 setup` prepares compiled files (Python files already translated for a faster start).
- Stata tests: cases `choose-offline`, `dialog-offline`, `setup-full-offline`, `setup-compile-offline`, `choose-live`, and `dialog-window` in Stata's own window.
- Documents: README, help file, package description and project notes. `choose` comes first.

### Corrections to the plan

- Links on one line: the real limit is 762 bytes for all links of a screen row together, not 900. The shorter limit is now a rule and a test.
- Compiled files take about 70 MB, not 52: the first number left out Python's standard library. Setup asks for 128 MB free. Processor time for one start fell from about 1.04 to between 0.34 and 0.38 seconds.
- No button of the dialog stays silent, and no code is selected in advance.
- The printed command for a dataset without reported availability is `describe`, which shows its columns.

### Review

Four fresh reviews, one for each part of the code and one for the tests and the whole branch: no serious finding. All medium and small findings were fixed or answered. The last one put 70 deliberate errors into copies; 20 went unnoticed, 5 of them harmless. Tests for the other 15 were added, and each now fails when its rule is broken.

### Evidence

| ID | Result | Evidence |
|----|--------|----------|
| V1 | passed | 241 Python tests |
| V2 | passed | 14 offline Stata cases, old and new |
| V3 | passed | four live cases. `choose-live`: 19 screens, each count and list equal to a separate py-xcore answer; downloads of 101 (Kenya population), 16 (Kenya Gini), 3 (rice) and 36 rows (Kenya and United States, 2015 to 2020) as promised on the last screen |
| V4 | passed | case `dialog-window`, in its own Stata window |
| V5 | passed after a fix | 55 deliberate errors in copies: 49 caught; 3 more have no effect on a user; 3 about damaged replies went unnoticed. Tests were added for those 3 (commit aacbbe2), and each error now makes a test fail |
| V6 | passed | four independent reviews, no open finding |
| V7 | on the pull request | full run installed from GitHub at the final commit, posted as the commit status `local/pilot-checks` |
| V8 | before the merge | the owner's test in Stata and in Positron; the result is recorded on the pull request |

### Constraints

C1 to C4 hold: the reviews, and the runner's checks after each case. C5: written for Stata 16, run only on StataNow 19.5.

### Not done

- No program tests a physical click, the clipboard, the Help button or the look of the dialog: part of the owner's test.
- Links and the dialog do not work in Positron, whose Stata extension shows plain text. Each screen prints the commands to type.
- Not run: Stata 16, Windows, Intel Macs, a second account on the same Mac.
- Listing all agencies waits for py-xcore issue 60.
