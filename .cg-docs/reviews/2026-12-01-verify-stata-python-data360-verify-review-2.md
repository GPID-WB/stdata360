---
date: 2026-12-01
depth: light
parent-review: .cg-docs/reviews/2026-12-01-verify-stata-python-data360-review.md
type: verification
findings:
  P2.1: fixed
---

# Data360 Fix Verification, Pass 2

Scope: `README.md` and the four Data360 test files in the local working tree relative to `134cdf2`. The previous verification report records the three fixes under review. These checks do not apply to the published draft pull request. No implementation changes were made.

Both reviewers confirmed the three prior fixes. No P0 or P1 findings. One new P2 test gap remains. The code-quality reviewer found no additional issues.

## Findings

- **[P2.1]** [cg-testing] `tests/data360_reference.py:123-135`, `tests/test_data360_reference.py:25-34,101-118`, `tests/verify_data360_offline.do:19-22`: The offline tests check the query sent to the client and the reference record separately, but do not compare them. In a read-only probe, changing only the recorded country from `KEN` to `UGA` left all six Python tests and the Stata offline suite passing, even though the stand-in still received `KEN`. The current query is correct. Add an offline check that compares the request saved in `reference.json` to the arguments the stand-in actually received, without deriving the expected result from `REQUEST`.

## Executed Checks

- All six Python unit tests passed.
- The code-quality reviewer changed each of the four query arguments separately. The offline client rejected all four changes. The reviewer also confirmed that an unrelated Python error fails the offline suite and that a missing output folder stops the reference command before it starts the client.
- Native Stata offline checks passed with data already in memory: the valid transfer and four expected rejections completed, and the data were preserved.
- A fresh standalone reference and a separate native Stata call to the Data360 test service matched all 36 rows before rounding and after import. The controlled client failure produced no CSV. A second live run confirmed that data already in memory were preserved.
- The Windows PowerShell commands were inspected but not run on Windows. Production Data360 was not tested.
