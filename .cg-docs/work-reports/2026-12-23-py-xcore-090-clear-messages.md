# Work report: py-xcore 0.9.0 with its tested libraries, and clear download messages (step 1)

- Plan: `.cg-docs/plans/2026-12-23-py-xcore-090-clear-messages.md`. Deviation policy: `ask`; nothing needed asking.
- Branch: `feat/py-xcore-090-clear-messages`. ClickUp: `1gar0bkq2jg` and `1gar0bkpcw0`.
- Way of working: one coordinating session wrote the instructions, judged the results and did the final review. Separate helpers wrote the code, wrote the documents, reviewed the code, ran the checks and re-checked the fixes.
- Run folders (local, temporary): `~/temp/stdata360-step1/`.

## Run: 2026-12-23

### Completed steps

- Step 1 (pins, version 0.3.0): py-xcore 0.9.0, commit `0c43e68c18578df5fde3b866a4aa9dc46110d86b`, release-tag zip.
- Step 2 (setup): the script takes the address of the release's `constraints.txt` as a seventh argument and passes it to `uv pip install` with `-c`. The ready file records that address.
- Step 3 (errors): `download_failure()` in `stdata360_handoff.py` sorts every `PyXcoreError` in plain Python. New codes 8371 `request_refused` and 8372 `no_data`; 8366 `download_failed` now covers service failures only.
- Steps 4 and 5 (Stata cases, help file, README, project notes): done.
- Step 6: evidence below; the pull request carries the full run on its final commit.

### Decisions

- D1. The message for a mistake that py-xcore finds before sending names all four options (`agency()`, `dataflow()`, `key()`, `start()`). Why: py-xcore gives the same error class for all of them; its own text, shown below, says which one.
- D2. A 404 or 400 names the options by the kind of address that was asked for: the dataset's structure (`agency()`, `dataflow()`) or its data (`key()`, `start()`). Only the part before `?` is read, because `start()` ends up after it.
- D3. Status 200 with an error means that py-xcore could not read the answer, for example a login page. It is 8366, with its own sentence and no advice about the internet connection.
- D4. "Already set up" requires the ready file to hold the exact address of the tested list. Why: a private Python made without the list may hold other library versions. A 0.2.0 private Python is rebuilt anyway, because it holds py-xcore 0.7.0.
- D5. The live version check reads two kinds of condition from the published list (Python version, and the system a line is for) and stops on any other kind. Why: a condition it cannot read must not pass unnoticed.

### Review

First review: 4 findings, all fixed.

1. Messages blamed `key()` and `start()` for mistakes in `agency()` or `dataflow()` (D1, D2).
2. The live version check used the numpy line meant for Python 3.14 (D5).
3. An unreadable answer was reported as "answered with status 200" (D3).
4. "Already set up" ignored the tested list (D4).

Re-check of the fixes by a fresh reviewer: 1, 3 and 4 confirmed. Finding 2 was only partly fixed: the check did not know the list's Windows-only `tzdata` line and so failed on a correct setup. Fixed, with that line in the unit test. The `?` rule in D2 also comes from this re-check.

### Evidence

| ID | Result | Evidence |
|----|--------|----------|
| V1 | passed | `tests/test_stdata360_handoff.py`, 69 tests |
| V2 | passed | `tests/test_stdata360_setup.py`, 45 tests, including that the two copies of the script are identical |
| V3 | passed | the seven offline Stata cases, 0 failures (`coord-suite-1`) |
| V4 | passed | both Pythons built by the live setup: 25 of 25 library versions equal the published list. uv 0.12.0 gave Python 3.13.14; the downloaded uv 0.14.0 gave Python 3.13.18 |
| V5 | passed | Kenya equals the reference; `XXX` and an unknown dataset give 8371; Kenya from 2090 gives 8372 |
| V6 | passed | five deliberate changes to the rules, and undoing each of the four review fixes: a test failed every time |
| V7 | before the merge | the owner's test in Stata opened from the Dock; the result is recorded on the pull request |
| V8 | on the pull request | full run installed from GitHub at the final commit, posted as the commit status `local/pilot-checks` |

In `coord-suite-1`, `setup-live/versions` failed because of the `tzdata` line above. The corrected check was then run on the same two Pythons and passed. V8 runs the whole case again.

### Constraints

C1 to C5 hold: unit tests on imports and on the permanent Python setting, the `switch` and `get-offline` cases, and the runner's checks after each case (real private Python and `.venv` unchanged).

### Not done

- An answer whose rows hold only attributes and no values was not seen in the service, so it was not tested. It would become a frame, not code 8372.
