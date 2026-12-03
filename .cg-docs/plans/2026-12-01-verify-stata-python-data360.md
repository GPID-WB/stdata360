---
date: 2026-12-01
title: "Verify Stata retrieves Data360 data through Python"
status: completed
completed-date: 2026-12-01
scope: "Lightweight"
brainstorm: null
language: "both"
estimated-effort: "small"
deviation-policy: "ask"
artifact-schema-version: 1
execution-report: .cg-docs/work-reports/2026-12-01-verify-stata-python-data360.md
tags: [stata, python, data360, integration-test]
---

# Plan: Verify Stata retrieves Data360 data through Python

## Objective

Verify that Stata can call the preliminary `py_xcore` client and load the Kenya population series defined by `temp/toy-example.qmd`.

## Context

The charter requires Python, not Stata, to contact Data360. The repository has a Python-only example but no existing Stata command or test to reuse. Use Stata's built-in Python support, a compatible Python interpreter, and the installed preliminary `py_xcore` with its existing pandas dependency. The local `.venv` uses Python 3.13, but Stata compatibility and the client import must be checked at execution. Quarto rendering and new runtime dependencies are not needed.

## Requirements

| ID | Requirement | Source |
|----|-------------|--------|
| R1 | Reproduce the dataflow list and Kenya population query in standalone Python. | `temp/toy-example.qmd` |
| R2 | Call the same Python client from Stata and check that the loaded rows match the standalone result. | User request and `compound-gpid.md` |
| R3 | Surface a client failure in Stata without presenting partial or stale results as success. | Approved completion contract |

## Implementation Steps

### 1. Establish the Python reference

- **Requirements**: R1
- **Files**: `temp/toy-example.qmd` (read only); run-specific reference file (temporary).
- **Details**: Run the example's Python blocks without rendering. Use `https://idpms-qa.worldbank.org/disseminate/sdmx`, agency `WB.DEC`, dataflow `DF_WDI_POPULATION`, key `KEN.POP._T._T._T.PS.A`, and `start_period="2015"`. Confirm the listing includes the dataflow. Identify the actual period and observation value columns from `dataset.data`, check the returned series dimensions against the key where present, and save sorted year and population rows to a run-specific CSV without rounding. Keep the reference separate from the result retrieved by Stata. Record the Python executable and version, client version or source revision, and query. Close the client even if the request fails.
- **Test Scenarios**: The example returns a nonempty annual series; an empty response, wrong series, invalid year or value, or unavailable client or service fails the reference check.
- **Tests**: Execute the Python blocks with the selected interpreter and check the listing and reference rows before proceeding.
- **Acceptance criteria**: The flow is present and the reference has unique, nonmissing integer years starting at 2015 and nonmissing positive population values.

### 2. Run the same query from Stata and check error handling

- **Requirements**: R2, R3
- **Files**: `tests/verify_data360.do` (new); run-specific Python reference (input only).
- **Details**: Use a fresh Stata session and `python query` to confirm the Python setup. Invoke Python within Stata, record the interpreter and client identity, repeat the listing and live query, and pass the result back to Stata. A temporary CSV is sufficient; preserve the population values as Stata `double` to avoid loss of precision. Check the listing and assert a nonempty result, a first year of 2015, unique and nonmissing integer years, and nonmissing positive population values. Compare sorted year/value rows to the standalone reference, requiring the same row count and year set, with no unmatched rows or changed values. Exercise the same retrieval path with a test client that raises a controlled exception before data transfer; check the Stata return code and that the failed run does not publish a result. Do not overwrite existing data or a previous output with an incomplete result.
- **Test Scenarios**: Live query matches the reference; missing or duplicate years, invalid values, and mismatched rows fail; a controlled client exception fails without contacting the service.
- **Tests**: Run `do tests/verify_data360.do` in a fresh Stata session. Include both live and controlled error checks and make a failed assertion return a nonzero status.
- **Acceptance criteria**: The live comparison passes, the controlled failure is visible, and the execution report records both results.

## Testing Strategy

Run the standalone check first, then the Stata live comparison using the same environment and a reference from the same run. Run the controlled error check independently of service availability. Record outcomes as passed, failed, or blocked; the offline error check cannot replace a live pass.

## Documentation Checklist

- Document prerequisites, the reference input, the command to run, and expected results in the Stata test and execution report. Do not record credentials or commit reference data.

## Risks & Mitigations

| Risk | Mitigation |
|------|------------|
| Stata and standalone Python use different environments. | Check interpreter and client identity before comparing data. |
| The test service is unavailable or changes between calls. | Use the same query and same-run reference; distinguish service failure from a Stata mismatch. |
| Stata loses numeric precision on import. | Use double precision and compare every year/value pair. |

## Out of Scope

Production Stata command, changes to `py_xcore`, production Data360 checks, and other datasets.

## Completion Contract

### Outcome

Stata calls the preliminary `py_xcore` package and loads Kenya's annual total population from 2015 onward from the Data360 test service. The Stata data match a separate Python run of the same example.

### Verification Surface

| ID | Evidence Required | Command/Artifact | Required |
|----|-------------------|------------------|----------|
| V1 | Python lists `WB.DEC` dataflows, finds `DF_WDI_POPULATION`, and retrieves nonempty Kenya population data for 2015 onward. | Run the Python blocks in `temp/toy-example.qmd` without rendering; record versions, request, and reference rows. | yes |
| V2 | Stata uses the intended Python environment, calls the same client, and loads matching years and values; missing or duplicate years and missing or nonpositive values fail. | `do tests/verify_data360.do` in a fresh Stata session; compare sorted rows with the same-run reference. | yes |
| V3 | A controlled Python client error is visible in Stata and does not present partial or stale results as success. | Offline error case in `tests/verify_data360.do`. | yes |

### Constraints

| ID | Constraint | Check |
|----|------------|-------|
| C1 | Only `py_xcore` contacts Data360. | Check that the Stata test calls Python and contains no direct web request. |
| C2 | Keep the example unchanged and do not freeze live values as permanent expectations. | Check file changes and compare with the same-run Python reference. |

### Boundaries

- Allowed: A repeatable Stata test, a separate Python reference run, and execution evidence for the example.
- Out of scope: A production Stata command, changes to `py_xcore`, and production service checks.

### Iteration Policy

1. Run the standalone Python example first to separate client and service failures from Stata failures.
2. Compare the Stata output with the Python reference and verify the controlled error case.
3. Record mismatches. Ask before changing the endpoint, query, data checks, or scope.

### Blocked-Stop Conditions

- Stata cannot start a compatible Python, the client is unavailable, or test-service access prevents required verification.
- Required checks still fail after a setup correction or one retry for a temporary service failure.
- Required evidence cannot be recorded or a required deviation has not been approved.
