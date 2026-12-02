---
date: 2026-12-01
depth: data-risk
type: standard
plan: .cg-docs/plans/2026-12-01-verify-stata-python-data360.md
findings:
  P1.1: fixed
  P2.1: fixed
  P2.2: fixed
  P2.3: fixed
---

# Data360 verification review

**Verdict: Request changes.** The test-service run confirms the local Stata-to-Python connection and equality of imported values for 36 rows. The test can still report success without verifying which series it received. No P0 findings; one P1 and three P2 findings. Four finding IDs, all open.

**Scope:** Exactly `134cdf2^` to `134cdf2`, five changed files. The explicit `data-risk` route took precedence. Nested specialist dispatch was unavailable. One reviewer covered the eight review areas directly: code quality, testing, documentation, version control, repeatability, performance, architecture, and data quality. No independent specialist review is claimed. The project knowledge search returned the scoped plan and no separate prior lesson. No fixes, protected-artifact changes, commits, or pushes were made.

## Findings

### P1: Must fix before relying on the verification

- **[P1.1]** [manual] `tests/verify_data360.do:68-73`, `.cg-docs/work-reports/2026-12-01-verify-stata-python-data360.md:36`: Missing series labels do not stop the test. A probe using the committed Python block accepted and sent unlabeled year/value rows to the CSV writer. The same probe rejected an explicitly wrong country (`UGA`). The reference instructions also check the labels only when present, per the plan. If the shared Python client returns identical rows with the labels missing, the comparison can pass without establishing that those rows are Kenya's annual total population. This is a verification defect, not evidence of wrong live data: the standalone review run saw all seven expected dimensions. Require the labels, or validate their equivalents in the response's series metadata, in both paths. Add an offline case that rejects missing and wrong labels before export.

### P2: Should fix

- **[P2.1]** [manual] `tests/verify_data360.do:100-104,115-117`: "Matched exactly" only means equal after both files have gone through the same numeric conversion. In a live rerun with a modified reference, changing the 2015 source value from `47088526` to `47088526.0000000001` still produced a 36-row exact-match PASS and return code `0`. This demonstrates a limit of the check, not a loss in the unmodified run. Compare original numeric text as exact decimals as well as checking Stata's imported numbers, or state the double-precision limit explicitly. Add a repeatable offline case for a difference that rounds away.
- **[P2.2]** [manual] `tests/verify_data360.do:49-58`, `.cg-docs/work-reports/2026-12-01-verify-stata-python-data360.md:46-56`: The adjacent JSON checks the Python environment, but it does not identify the request, retrieval time, or which CSV was produced. A stale or substituted CSV with the same environment details can pass if the imported values agree. In the precision probe, the same environment record was accepted for the modified CSV. Have the reference runner record the endpoint, agency, series key, start year, retrieval time, and a checksum of the CSV. Validate the record before comparing, and keep reference data outside Git.
- **[P2.3]** [manual] `.cg-docs/work-reports/2026-12-01-verify-stata-python-data360.md:28-36,61-65`, `tests/verify_data360.do:77-96`: The documented rerun depends on `temp/toy-example.qmd`, which is ignored and absent from the commit, and an already installed preliminary Python client. The six bad-reference checks are described but not runnable from the tracked files. Give teammates a tracked reference command or an approved source and exact setup steps for the client and example. Add a small synthetic offline case that exercises successful transfer, a changed value, and a missing year without using the live service or committing live numbers.

## Verification

**Executed in this review:**

- `git diff --check 134cdf2^ 134cdf2` passed. Confirmed that the Stata script used for the reruns matched the commit and that the example is ignored and absent from the commit.
- A standalone Python 3.13.13 / `py-xcore` 0.6.0 query found two flows and 36 consecutive years (2015-2050), all seven expected series dimensions, and positive finite values. A separate native Stata call matched all 36 imported pairs with return code `0` and left a test dataset in memory unchanged. Only the Data360 test service was checked.
- The committed `offline` mode ran in a fresh native Stata session. The controlled error was visible as `r(7102)`. The checks for client close and no CSV passed. The do-file returned `0` and left the test dataset unchanged.
- The altered-reference precision probe returned `0`; the missing-label probe reached export and its wrong-country control did not. The label probe ran the embedded Python block extracted from the commit with a test client and did not contact the service or write a CSV.

**Prior evidence only:** The work report records six bad-reference cases and data preservation after each failure. This review did not rerun that set, the original saved reference, or the original red-phase run. The fresh live pass does not validate production Data360 or verify that both clients would detect unexpected truncation at the same year.

**Fix triage advisory (review stage):** Use a model that can check evidence independently and run Stata/Python regression tests. High effort is useful for the series-identity and precision fixes; medium effort can suffice for the repeat instructions. These are suggestions. Availability can differ by platform and date, and the user chooses the model and effort.
