---
date: 2026-12-01
depth: light
parent-review: .cg-docs/reviews/2026-12-01-verify-stata-python-data360-review.md
type: verification
findings:
  P2.1: fixed
  P2.2: fixed
  P2.3: fixed
---

# Data360 Fix Verification

Scope: the five implementation, test, and README files in the working tree relative to `134cdf2`, including untracked tests. The parent review is context. Unrelated ClickUp setup files and the production Data360 service are out of scope. No fixes were applied in verification mode.

Verdict: Changes requested. Both reviewers returned usable results. There are no P0 or P1 findings and three open P2 findings. The live and offline runs passed, but the offline tests can miss changes to the query or accept an error for the wrong reason.

## Findings

- **[P2.1]** [cg-testing] `tests/test_data360_reference.py:22-26`, `tests/data360_reference.py:60-62`, `tests/verify_data360.do:47-57`: The offline stand-in does not verify the arguments sent to the client. Changing the requested start period to 2016 in a read-only probe, while leaving the recorded request at 2015, did not change the positive or negative synthetic test outcomes. The offline checks could miss a mismatch between the request sent and the request recorded. Add assertions for the agency, flow, series key, and start period at the client boundary. Define the expected values independently of the code under test.
- **[P2.2]** [cg-code-quality] `tests/verify_data360_offline.do:30-44`, `tests/verify_data360.do:46-59`: The offline suite checks only `r(7102)`, Stata's generic Python error code, for the four invalid cases. In a native Stata probe, an unrelated setup error in all four cases still produced a passing suite. Check a distinct validation identifier for each negative case in addition to the return code.
- **[P2.3]** [cg-code-quality] `README.md:13-36`, `tests/data360_reference.py:75-80`: The setup gives the Windows interpreter path only for Stata, not the shell commands. The instructions also do not say to create the output folder first, and the script discovers a missing directory only after it contacts Data360. Document the Windows shell paths and the directory creation step. Check the output directory before retrieval.

## Evidence

- Series identity: Python and Stata rejected missing and wrong labels. Python also checked a null label.
- Precision: both suites rejected a decimal difference that would disappear on conversion to double precision.
- Reference checks: Python rejected mismatched request and environment records, invalid, stale, and future times, and an altered CSV.
- Repeatability: the documented client revision installed in a fresh Python environment. All four Python tests passed. The native Stata offline suite passed and preserved data in memory. The fresh live run matched all 36 rows before rounding and after Stata import. A reference path containing spaces also passed.
