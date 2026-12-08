---
date: 2026-12-07
title: "After the pilot: one-command setup first, then an internal test round"
trigger: "post-milestone"
outcome: "roadmap-updated"
---

# Strategy Session: After the pilot, one-command setup first

## Context at Session Start

- The first two milestones were done: the Stata to Python check (1 Dec) and the first installable pilot (3 Dec, PR #3, then README fix PR #4).
- Roadmap: 3 milestones, 4 features (2 done, 2 unstarted ideas in "Later improvements").
- The charter's Current Focus still described the 1 Dec check.
- Open pilot items: the owner opening `help stdata360` in the Stata window (optional), and recording lessons with `/cg-compound`.

## Discussion Summary

- **Owner's hands-on test (7 Dec).** The owner installed the package and ran a step-by-step test.
  - The "unsupported Python" message appeared as designed. Stata's default Python on the owner's Mac is 3.15, and py-xcore 0.6.0 declares Python 3.11 to 3.14 only.
  - The owner pointed out that users cannot be expected to build a Python environment and find its path. This is acceptable for a few testers, but not for real users. Both end users and testers have little experience with Python environments.
  - Step 12 failed: a series code that does not exist (`XXX.POP._T._T._T.PS.A`) returned an empty frame instead of an error. py-xcore returns an empty table without an error, and stdata360 copies it.
- **Testers.** The owner is the only tester for the next rounds. Then several Bank colleagues will test on Windows and Mac, with varied setups: some have Anaconda, others something else, and the details are unknown.
- **Options for Python setup.**
  - Keep the manual setup.
  - Add a `stdata360 setup` command that uses uv to make a private Python with the tested py-xcore and point Stata to it. This reverses the pilot's "install nothing" rule.
  - Run py-xcore as a separate program instead of inside Stata.
- **Requests to the py-xcore developer:** a normal release on PyPI, support for current Python versions, and more. These were collected in ClickUp.
- **Default frame names.** The owner asked for a simple numbered sequence (for example `data360_1`), not names based on Data360 codes.

## Proposed Changes

- New milestone "One-command setup, tested by the owner" (Mac): `stdata360 setup`, default frame names, and a clear message when a series has no data.
- New milestone "Internal test round on Windows and Mac": setup works on Bank Windows laptops and leaves an existing Python untouched, plus a one-page tester guide.
- Add to "Later improvements": run py-xcore as a separate program, only if `stdata360 setup` runs into trouble.
- No change to the finished milestones or the two existing later ideas.
- Requests to py-xcore are kept in ClickUp, not in the roadmap.

## Decision

The owner approved the proposal. Applied to `roadmap.json`:

- Added milestone `one-command-setup-tested-by-owner` with features `stdata360-setup-command`, `default-frame-names` and `clear-message-when-a-series-has-no-data`.
- Added milestone `internal-test-round-on-windows-and-mac` with features `setup-works-on-bank-windows-laptops-and-leaves-existing-python-untouched` and `one-page-tester-guide-for-mac-and-windows`.
- Added feature `run-py-xcore-as-a-separate-program` to `later-improvements`.

ClickUp subtasks created under root `1gar0bkp2q0`, at the owner's request:

- `1gar0bkpax5` "Default frame names for stdata360 get" (backlog). Open choice: `data360_1` or `Data3601`.
- `1gar0bkpaxa` "Suggestions for the py-xcore developer" (to do). It holds 21 labelled suggestions (A1 to F2) with priorities, for the owner to review before sharing with the developer.

Still open: the owner wrote "Datatrace C API". This was read as the Data360 xcore service that py-xcore calls, but the owner has not confirmed it.

## Charter Updates

- Current Focus changed from the 1 Dec check to: "One-command setup tested by the owner on a Mac: `stdata360 setup`, default frame names, and a clear message when a series has no data. In parallel, review the suggestions for py-xcore (ClickUp 1gar0bkpaxa) and share the agreed ones with its developer."
- `last-reviewed` set to 2026-12-07.
- The old text is archived in `.cg-docs/archive/charter-history.md`.
