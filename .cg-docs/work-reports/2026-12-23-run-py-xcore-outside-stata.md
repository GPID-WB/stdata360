# Work report: run py-xcore as a separate program, outside Stata (step 2)

- Plan: `.cg-docs/plans/2026-12-23-run-py-xcore-outside-stata.md`. Deviation policy: `ask`; nothing needed asking.
- Branch: `feat/run-py-xcore-outside-stata`. ClickUp: `1gar0bkq2jh`. Version 0.4.0.
- Way of working: one coordinating session wrote the instructions, judged the results and did the final review. Separate helpers challenged the plan, wrote the code, the Stata tests and the documents, reviewed the result, fixed the findings, re-checked the fixes and ran the checks.
- Run folders (local, temporary): `~/temp/stdata360-step2/`.

## Run: 2026-12-23

### Completed steps

- Steps 1 to 3 (package): `stdata360_handoff.py` is a program with its own request, result, message and data files. `check` and `get` start it through a small `/bin/sh` script and never start or change Stata's Python. Code 8370 is for `setup` only; 8373 `program_failed` is new; `r(switched)` and `r(restart_needed)` are gone.
- Step 4 (Stata tests): the real installed program runs with a stand-in client and blocked connections. `sessions` replaces `switch`; `hosted` starts Stata inside another Python; `get-preserve` was split from `get-offline` to save time.
- Step 5 (documents): README, help file, package description and project notes.
- Step 6: evidence below; the pull request carries the full run on its final commit.

### Decisions

- D1. A Python that finds py-xcore only through Stata's `python set userpath` stops with 8364 (0.3.0 accepted it). It is a documented limit, like `PYTHONPATH` in the plan. Why: passing that path on would be new design, and `stdata360 setup` or an install in the Python itself solves it.
- D2. The launcher and the setup script unset `__PYVENV_LAUNCHER__` and `PYTHONEXECUTABLE`. Why: on a Mac they redirect a Python even with `-E` or `-I`, so the plan's `-E` alone was not enough. With them set, setup deleted a good private Python.
- D3. Option text that is not UTF-8 stops with 198 before the program starts. Why: it gave 8373 and advice about setup, which cannot help.

### Review

First review (fresh, code and tests): no wrong, lost or reordered cell; 3 medium and 4 small findings, all real, all closed.

1. Nine rules had no test that failed without them. Each has one now, Break and Python below 3.11 included.
2. `python set userpath` (D1).
3. Option text that is not UTF-8 (D3).
4. Stata's own reason for a failed copy was hidden; it is shown now.
5. Braces in paths and addresses were read as display codes; they are shown as typed now.
6. The two Mac settings (D2), in `check` and `get`.
7. Broken Unicode in a cell gave 8373; it gives 8367 with column and row now.

Re-check by another fresh reviewer: all seven closed. One new small point, the two Mac settings in `setup` (D2), was fixed and has a test.

### Evidence

| ID | Result | Evidence |
|----|--------|----------|
| V1 | passed | 139 Python tests |
| V2 | passed | the nine offline Stata cases, 0 failures (`part5/suite`); after the last fix, `setup-offline` again |
| V3 | passed | `hosted` with version 0.3.0 stops with code 8370 |
| V4 | passed | live Kenya equals the reference, 36 rows by 12 columns, 2.6 seconds; live setup passed |
| V5 | passed | 13 deliberate errors: tests caught 12. The other, a result written before the data file is closed, showed a missing test; that test was added and catches it. 18 rules removed one by one in the fixes: all caught |
| V6 | passed | two independent reviews, no open finding |
| V7 | on the pull request | full run installed from GitHub at the final commit, posted as the commit status `local/pilot-checks` |
| V8 | before the merge | the owner's test in Stata from the Dock and in the Stata MCP; the result is recorded on the pull request |

Before the owner's test, the coordinator ran `check` and the live Kenya download in the VS Code Stata MCP, whose Stata lives inside Python 3.11: both worked, and that Python and the data in memory were unchanged.

### Constraints

C1 to C4 hold: the reviews, the `sessions` and `hosted` cases, and the runner's checks after each case (real private Python and `.venv` unchanged). C5: written for Stata 16, run only on StataNow 19.5.

### Not done

- Windows: the start line is written and was not run (step 5 of the roadmap).
- The Break button of the Stata window was not tried by a program. Ctrl-C in a terminal Stata is tested.
