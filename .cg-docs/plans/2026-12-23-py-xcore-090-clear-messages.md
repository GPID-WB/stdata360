---
date: 2026-12-23
title: "Step 1: py-xcore 0.9.0 with its tested libraries, and clear download messages"
status: completed
scope: "Standard"
brainstorm: null
language: "both"
estimated-effort: "medium"
deviation-policy: "ask"
artifact-schema-version: 1
phases: 2  # convenience hint -- may be stale; always recount from ## Phase headers
completed-phases: [1, 2]
tags: [py-xcore, setup, constraints, errors, no-data, stata, python]
---

# Plan: Step 1, py-xcore 0.9.0 with its tested libraries, and clear download messages

## Objective

stdata360 0.3.0 runs with py-xcore 0.9.0 and exactly the library versions its developer tested. `stdata360 get` tells three cases apart, each with its own message and return code: a mistake in the request, a valid request with no data, and a service that fails or cannot be reached. This is step 1 of the roadmap (milestone 3), ClickUp `1gar0bkq2jg` and `1gar0bkpcw0`.

## Context

- **Decision.** The owner approved the roadmap on 23 Dec 2026, including step 2 (py-xcore as a separate program). Step 1 comes first. It must not build anything that step 2 would throw away, so the rule that sorts errors stays in plain Python, free of Stata calls (R7).
- **Current code (0.2.0, `main` at `3a82064`).**
  - `stdata360_settings` in `stdata360.ado` holds the tested version, commit and zip address.
  - `library_errors()` in `stdata360_handoff.py` catches `PysdmxError` and every `ValueError`, and reports all of them with code 8366.
  - An empty table becomes a frame with 0 rows and no error.
  - `stdata360_setup.sh` runs `uv pip install` without fixed library versions. The ado-file holds a copy of that script, and `tests/setup_script_copy.py --update` refreshes it.
- **Facts measured on 23 Dec 2026** (Mac, Python 3.13.13, test service; probe in `~/temp/stdata360-roadmap/step1/probe.py`):

| Fact | Request | What py-xcore 0.9.0 does |
|---|---|---|
| F1 | code `XXX` for the country | `UnknownCodeError` (a `QueryError`), with `.component` = `REF_AREA` and `.codes` = `("XXX",)`; the text suggests similar codes |
| F2 | code `ken` (small letters) | the same error; codes must match exactly |
| F3 | key with 9 parts for 7 dimensions | `QueryError` |
| F4 | dataset or agency that does not exist | `ServiceNotFoundError`, status 404 |
| F5 | `start(abc)` | `ServiceBadRequestError`, status 400 |
| F6 | address that cannot be reached | `ServiceUnavailableError`, no status |
| F7 | valid request, no data (from 2090) | an empty table with 12 columns, no error |

- **More facts.**
  - **F8.** With only the three pins changed, `stdata360 check` passes and the Kenya download gives the same 61 rows and 12 columns.
  - **F9.** `uv pip install "py-xcore @ <0.9.0 zip>" -c <constraints.txt address>` installs 25 packages, and every version equals the published list. Without `-c`, the owner's private Python holds newer ones: pandas 3.1.2 (tested 3.0.5), pyarrow 25.0.1 (24.0.0), numpy 2.5.5 (2.2.6).
  - **F10.** `ServiceBadRequestError` also covers 401, 403, 409 and other 4xx answers, so the class alone does not prove a mistake by the user. The status does.
  - **F11.** py-xcore's own text says that any error outside `PyXcoreError` is a defect. A plain `ValueError` now comes only from a badly built client.

## Requirements

| ID | Requirement | Source |
|----|-------------|--------|
| R1 | The tested library is py-xcore 0.9.0, commit `0c43e68c18578df5fde3b866a4aa9dc46110d86b`, from its release-tag zip, everywhere the version is recorded | Roadmap step 1 |
| R2 | `stdata360 setup` installs the library versions in the release's `constraints.txt`; the instructions for a setup by hand use the same list | Roadmap step 1; F9 |
| R3 | A mistake in the request stops with the new code 8371, `request_refused`. The message names the wrong part in plain words and shows py-xcore's own text | Roadmap step 1; F1 to F5 |
| R4 | A valid request with no data stops with the new code 8372, `no_data`, and creates no frame | ClickUp `1gar0bkpcw0`; F7 |
| R5 | A service that fails or cannot be reached stops with code 8366, `download_failed`. The message says the request may be fine and what to try | Roadmap step 1; F6 |
| R6 | Any error outside `PyXcoreError` is a defect and reaches Stata as Python's own error | F11 |
| R7 | The rule that sorts errors is one function in plain Python, with no Stata calls | Step 2 will reuse it |
| R8 | Version 0.3.0 in all places that hold it | Project rule |
| R9 | Help file, README and project notes describe the new version, codes and messages | Project rule |

## Phase 1: The change

### 1. Move to py-xcore 0.9.0 and version 0.3.0

- **Requirements**: R1, R8
- **Files**: `stdata360.ado` (section 2 and the `*!` line), `stdata360_handoff.py` (`HANDOFF_VERSION`, docstring examples), `stdata360.sthlp` (`*!` line), `stdata360.pkg`, the expected values in `tests/`
- **Details**: change the version, commit and zip address in `stdata360_settings`; add `pyxcore_constraints` = `https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt`. Update the project `.venv` to 0.9.0 with that list. The tests keep their own independent copies of the expected values.
- **Test Scenarios**: 0.9.0 from the zip or from the commit passes; 0.7.0 gives 8365 and the message says to restart and run setup.
- **Tests**: `tests/test_stdata360_handoff.py`, `tests/pilot_check.do`, `tests/pilot_guidance.do`
- **Acceptance criteria**: unit tests pass; a text search finds `0.7.0` only in dated records.

### 2. Setup installs the tested libraries

- **Requirements**: R2
- **Files**: `stdata360_setup.sh`, its copy in `stdata360.ado`, `stdata360_setup` and `stdata360_guidance` in `stdata360.ado`
- **Details**: the script takes a seventh argument, the address of the list, refuses it when empty, and passes it to `uv pip install` with `-c`. The ready file records it. Refresh the copy with `tests/setup_script_copy.py --update`. The lines for a setup by hand get the same `-c <address>`.
- **Test Scenarios**: the install call carries the address; a missing argument fails with step `arguments`; a list that cannot be downloaded fails with step `pyxcore`, code 8369 and no ready file; a private Python with 0.7.0 is rebuilt.
- **Tests**: `tests/test_stdata360_setup.py`, `tests/pilot_setup.do`, `tests/pilot_setup_live.do`
- **Acceptance criteria**: after a live setup, every installed version equals the published list.

### 3. Sort the errors, and stop when there is no data

- **Requirements**: R3, R4, R5, R6, R7
- **Files**: `stdata360_handoff.py`, `stdata360.ado` (sections 3 and 7)
- **Details**:
  - Replace `library_errors()` with one function that receives a `PyXcoreError` and returns the failure name, a short reason and the message lines. Rule: `QueryError`, a 404 or a 400 is `request_refused`; every other `PyXcoreError` is `download_failed`.
  - For `UnknownCodeError`, name the dimension and the codes, and say that codes must match exactly, capital letters included. For a 404, name the agency and the dataset. For a 400, say that the service did not accept the request, and to check `start()`.
  - After the download, a table with 0 rows is `no_data`. Test this before the copy rules, so that no frame is ever made.
  - Add `request_refused 8371` and `no_data 8372` to `stdata360_fail`.
- **Test Scenarios**: each row of F1 to F7; 401, 403 and 503 stay 8366; `KeyError` and plain `ValueError` reach Stata as Python errors (7102); the client is closed in every case.
- **Tests**: `tests/test_stdata360_handoff.py`
- **Acceptance criteria**: each case gives its code and message, leaves no frame, and leaves the user's data unchanged.

## Phase 2: Tests, documentation and verification

### 4. Stata cases

- **Requirements**: R2, R3, R4, R5, R6
- **Files**: `tests/pilot_stubs.py`, `tests/pilot_get_offline.do`, `tests/pilot_get_live.do`, `tests/pilot_install.do`, `tests/run_pilot_checks.py`
- **Details**: add stand-in errors for an unknown code, a refused key, 404, 400 and 403. The offline scenario `no_rows` changes from "frame with 0 rows" to code 8372 and no frame. Add three live requests: code `XXX` (8371), a dataset that does not exist (8371), and Kenya from 2090 (8372).
- **Test Scenarios**: every new code, with and without data in memory; no frame left behind.
- **Tests**: `run_pilot_checks.py --case get-offline install`, then `--case get-live --live`
- **Acceptance criteria**: all cases pass. Undoing the 0-rows test, the 400/404 rule or the `-c` option each makes at least one test fail.

### 5. Help file, README and project notes

- **Requirements**: R9
- **Files**: `stdata360.sthlp`, `README.md`, `stdata360.pkg`, `compound-gpid.context.md`, `compound-gpid.md` (Current Focus)
- **Details**: the versions, the two new codes, the changed meaning of 8366, and what an empty result does. In "open decisions", mark the one on library errors as settled. Current Focus points to the new roadmap.
- **Test Scenarios**: the `install` case reads the help file and finds every code.
- **Tests**: `run_pilot_checks.py --case install`
- **Acceptance criteria**: documentation review; no text says that an empty table makes a frame.

### 6. Verification and pull request

- **Requirements**: R1, R2, R3, R4, R5, R6, R7, R8, R9
- **Files**: execution report in `.cg-docs/work-reports/`, `roadmap.json`, `.cg-docs/active-state/current.json`
- **Details**: run the full project checks in independent parts at the same time. The closing records go into the pull request before the final run. The final run installs from the GitHub address of the exact head commit and is posted as the commit status `local/pilot-checks`. The owner tests in Stata opened from the Dock before the merge.
- **Test Scenarios**: all cases, offline and live; the owner's update from 0.2.0 (install, restart, check gives 8365, setup, restart, check, Kenya, `XXX`).
- **Tests**: `run_pilot_checks.py --case all --live`
- **Acceptance criteria**: V1 to V8 pass; merge only on the owner's word.

## Testing Strategy

- Unit tests in plain Python cover the sorting rule and the setup script. Stata cases run from a `net install` copy, with a stand-in client offline and the real service live.
- Independent cases run at the same time, each in its own run folder outside OneDrive.
- The change is reviewed, before the pull request, by a model from another company than the one that wrote it.

## Documentation Checklist

- [ ] `stdata360.sthlp`: versions, codes 8366, 8371 and 8372, empty result, open decisions
- [ ] `README.md`: the same, plus the install lines with the tested list
- [ ] `stdata360.pkg`: versions and date
- [ ] `compound-gpid.context.md` and `compound-gpid.md`

## Risks & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|------|-----------|--------|------------|
| A do-file that expects 8366 for a wrong key now gets 8371 | Low (the owner is the only user) | Confusion | Stated in the help file and the pull request; version 0.3.0 |
| After the update, the private Python still holds 0.7.0 | Certain | One extra step | `check` already stops with 8365 and gives the exact steps; the owner tests that path |
| A 400 or 404 has another cause than the user's request | Low | Misleading message | The message shows py-xcore's own text; only 400 and 404 count, never 401, 403 or 409 |
| The published list changes or disappears | Low | Setup fails or differs | Setup fails with a clear step; the live test compares the installed versions with the list |
| The test service is down during the live tests | Medium | Verification waits | Offline cases cover every message; live cases are repeated later |

## Out of Scope

- Running py-xcore as a separate program (step 2, `1gar0bkq2jh`), so the Stata MCP still cannot download after this step.
- Numeric columns, choosing by name, default frame names and listing (steps 3 and 4).
- Windows (step 5) and Python 3.15 (`1gar0bkpcw2`).
- Any change to py-xcore.

## Completion Contract

### Outcome

On the owner's Mac, stdata360 0.3.0 downloads the Kenya series with py-xcore 0.9.0 and its tested libraries. A wrong code, a request with no data and a service failure each stop with their own code and a clear message, and leave no frame.

### Verification Surface

| ID | Evidence Required | Command/Artifact | Required |
|----|-------------------|------------------|----------|
| V1 | Sorting rule: F1 to F7, plus 401, 403, 503, `KeyError` and plain `ValueError` | `.venv/bin/python -B -m unittest tests/test_stdata360_handoff.py` | yes |
| V2 | Setup script passes the tested list and fails cleanly without it; its two copies are identical | `.venv/bin/python -B -m unittest tests/test_stdata360_setup.py` | yes |
| V3 | Offline Stata cases, with the new codes and no frame left behind | `run_pilot_checks.py --case install check guidance get-offline setup-offline switch regression` | yes |
| V4 | Live setup: every installed version equals the published list | `run_pilot_checks.py --case setup-live --live` | yes |
| V5 | Live downloads: Kenya equals the reference; `XXX`, an unknown dataset and Kenya from 2090 give 8371, 8371 and 8372 | `run_pilot_checks.py --case get-live --live` | yes |
| V6 | Undoing each new rule makes a test fail | execution report | yes |
| V7 | Owner, in Stata opened from the Dock: update from 0.2.0, setup, check, Kenya, `XXX` | execution report | yes |
| V8 | Full run on the final pull-request commit, posted as a commit status | runner plus `gh` | yes |

### Constraints

| ID | Constraint | Check |
|----|------------|-------|
| C1 | Only py-xcore contacts Data360 | unit test on the handoff's imports |
| C2 | stdata360 never changes the user's permanent Python setting | unit test; `switch` case |
| C3 | Codes 8361 to 8365 and 8367 to 8370 keep their meaning. 8366 now covers service failures only | unit test on `stdata360_fail`; help file |
| C4 | A failure leaves no frame, and the user's data unchanged | `get-offline` errors case |
| C5 | Tests never touch the real private Python or the project `.venv` | runner checks after each case |

### Boundaries

- Allowed: `stdata360.ado`, `stdata360_handoff.py`, `stdata360_setup.sh`, `stdata360.sthlp`, `stdata360.pkg`, `README.md`, `tests/*`, `compound-gpid.md`, `compound-gpid.context.md`, `roadmap.json`, `.cg-docs/` records, the project `.venv`.
- Out of scope: everything listed under Out of Scope.

### Iteration Policy

1. Fix failing tests inside the boundaries.
2. If py-xcore 0.9.0 behaves differently from F1 to F9, record it in the execution report and adapt the message, not the meaning of a code.
3. If a requirement or a code's meaning would have to change, stop and ask the owner.

### Blocked-Stop Conditions

- The test service or GitHub cannot be reached for V4, V5 or V8.
- The `v0.9.0` tag or its `constraints.txt` disappears.
- Anything would require changing the user's permanent Python setting.
