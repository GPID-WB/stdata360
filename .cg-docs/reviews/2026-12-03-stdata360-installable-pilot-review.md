---
date: 2026-12-03
depth: full
type: standard
plan: .cg-docs/plans/2026-12-03-stdata360-installable-pilot.md
findings:
  P1.1: fixed
  P1.2: fixed
  P1.3: skipped
  P1.4: fixed
  P2.1: fixed
  P2.2: fixed
  P2.3: fixed
  P2.4: fixed
  P2.5: fixed
  P3.1: fixed
  P3.2: fixed
  P3.3: fixed
  P3.4: fixed
  P3.5: fixed
  P3.6: fixed
  P3.7: fixed
  P3.8: fixed
  P3.9: fixed
  P3.10: fixed
  P3.11: fixed
  P3.12: fixed
  P3.13: skipped
  P3.14: skipped
  P3.15: fixed
  P3.16: fixed
  P3.17: fixed
  P3.18: fixed
---

# Review: First installable stdata360 pilot

**Review mode**: full (auto-routing: the change adds an install path, a security-risk trigger). Mandatory emphasis: data quality, testing, adversarial probing.

**How it ran**: ten roles as four parallel reviewers (D39 in the execution report): code quality, architecture and performance; testing, data quality and reproducibility; documentation, version control and past lessons; adversarial. Each reviewer worked read-only on the uncommitted branch `feat/stdata360-installable-pilot`, with probes in `~/temp/stdata360-pilot/review/`. No request reached Data360, ClickUp or GitHub.

**Files reviewed**: 22 (5 package files, 13 test files, `README.md`, `.gitignore`, the work report and the state file).

**Findings**: 27 after merging duplicates (P0: 0, P1: 4, P2: 5, P3: 18). The original reviewer IDs that were merged are given in brackets.

## Review Report

### P1 — CRITICAL (must fix before merge)

- **[P1.1]** [cg-adversarial] `stdata360.ado:23,26,86,326` — The command expands the user's option text a second time, so Stata macro syntax inside an option value runs inside the package. [manual]
  **Why**: A value that reaches the command literally (through an escaped backtick or `macval()`), such as `` agency(`=filewrite("f.txt","e")') ``, wrote the file and sent `1` to py-xcore with return code 0. `agency(WB$S_DATE)` arrived as `WB 3 Dec 2026`. Breaks the safety rule that option values never run as code.
  **Fix**: `macval()` in the dispatcher (`stdata360_check`/`stdata360_get` calls), in the empty-argument check of `check`, and in `confirm new frame`. Add an offline test that passes such values and asserts they arrive literally and no file is written. (The reviewer verified the fix on a scratch copy.)
- **[P1.2]** [cg-data-quality, cg-adversarial, cg-code-quality] `stdata360_handoff.py:285-301` — A text cell holding a NUL character is silently cut short in the frame, with return code 0. [manual] (merged: tests P1.1, adversarial P2.1, code P3.2)
  **Why**: Probe: `"KEN\x00extra"` came back as `"KEN"`. Breaks "the transfer refuses what it cannot copy exactly".
  **Fix**: Refuse any cell containing NUL in `check_table` (8367, own reason); unit test and offline scenario.
- **[P1.3]** [cg-version-control] local `main` — Local `main` has 5 commits not on `origin/main` (`fcd0b8a` to `f47fd59`), and the feature branch is built on them. A separate remote branch `origin/test/data360-stata-python` has a commit with the same subject but different content. [manual]
  **Why**: A pull request from this branch would carry those 5 commits outside the pilot's ClickUp subtask and may conflict with the other branch.
  **Fix**: Owner decision before any push: how those commits reach `origin/main`; then rebase this branch so its pull request holds only pilot commits.
- **[P1.4]** [cg-documentation] `.cg-docs/work-reports/2026-12-03-stdata360-installable-pilot.md` — V10 is marked passed, but the Environment section does not exist and Constraints check, Remaining uncertainty and Final status are placeholders. Deviations are out of order. [manual]
  **Fix**: Complete the sections from `environment.json` of the final run and the plan's not-verified list.

### P2 — IMPORTANT (should fix)

- **[P2.1]** [cg-code-quality] `tests/run_pilot_checks.py:258` — `real_install_files` does not expand `~`, so on a machine with Stata's default folders the "real install untouched" check inspects nothing and passes. [safe_auto]
  **Fix**: `Path(...).expanduser()`; unit-free, add a note.
- **[P2.2]** [cg-testing] `tests/pilot_stubs.py:31-48` — The made-up tables have no cell content that a copy could quietly change (spaces at the ends, tabs, line breaks, braces, quotes). A mutation that strips spaces passed every check. [manual]
  **Fix**: Add a `tricky_text` table to the edge-case loop.
- **[P2.3]** [cg-documentation] `tests/run_pilot_checks.py:364,367`, `tests/pilot_get_live.do:4`, `tests/data360_reference.py:270`, `README.md` — These say to put the live reference in the run folder, which the runner refuses. [safe_auto]
  **Fix**: Say "a folder of its own, not the run folder".
- **[P2.4]** [cg-documentation] `stdata360.sthlp:208-214`, `README.md:52-55`, `stdata360.ado:289-291` — The py-xcore install command uses single quotes, which the Windows Command Prompt does not understand, and nothing says to use PowerShell. [safe_auto]
  **Fix**: Say "on Windows, in PowerShell" in all three places.
- **[P2.5]** [cg-version-control] `.cg-docs/active-state/current.json` — Out of date (`currentPhase: 2`, V4 to V11 pending). [safe_auto]
  **Fix**: Update before committing.

### P3 — MINOR

- **[P3.1]** [cg-code-quality] `tests/run_pilot_checks.py:403` — The regression wrapper path is passed unquoted, so a `--run-dir` with a space gives a false failure. [safe_auto]
- **[P3.2]** [cg-code-quality, cg-testing, cg-documentation] `stdata360_handoff.py:313-324` — `copy_table` catches every exception around the whole loop, not only around Stata's copy calls, so a handoff defect there would show as 8367 instead of 7102. [safe_auto] (merged: code P3.3, tests P3.2, docs P3.4)
- **[P3.3]** [cg-code-quality] `stdata360.ado:323` — A stray word before the comma gives 101, not the documented 198. [manual]
- **[P3.4]** [cg-testing] `stdata360.ado:353-363` — The row and column count check after the copy (8367, "copy is incomplete") is never reached by a test. [manual]
- **[P3.5]** [cg-data-quality] `stdata360_handoff.py:245-251` — The handoff and the reference both ignore the table's row labels (pandas index); content there would be dropped by both. [advisory]
- **[P3.6]** [cg-reproducibility] `tests/pilot_guidance.do:43-45` — The no-Python session assumes Stata has no stored Python setting; with one, it fails with a bare assertion. [manual]
- **[P3.7]** [cg-reproducibility] `tests/run_pilot_checks.py:521-530`, `README.md` — A run does not record pandas, pyarrow, pysdmx, httpx and numpy versions, on which the all-text table depends. [manual]
- **[P3.8]** [cg-documentation] `stdata360.sthlp:173-174,326-329` — "As you typed them" is inexact: Stata removes outer spaces and one pair of outer double quotes. [safe_auto]
- **[P3.9]** [cg-documentation] `README.md:142` — "Each session starts outside the repository" is not true for the `regression` case. [safe_auto]
- **[P3.10]** [cg-documentation] `stdata360.ado:42-43` — The version comment names 2 of the 4 places that hold the version, and the unit test checks only 2. [safe_auto]
- **[P3.11]** [cg-documentation] `stdata360.ado:329-330` — The frame-exists message suggests `frame drop`, which fails for the current frame. [safe_auto]
- **[P3.12]** [cg-documentation] `stdata360.ado:29` — `stdata360` with no subcommand prints `"" is not a subcommand`. [manual]
- **[P3.13]** [cg-version-control] `AGENTS.md`, `.clickup/project.json` — There is no CI, but the project rules require checks on the pull request commit. [advisory]
- **[P3.14]** [cg-learnings-researcher] `.cg-docs/solutions/` — No lesson has ever been captured. [advisory]
- **[P3.15]** [cg-adversarial] `stdata360.ado:323` — Stata's `syntax` inserts a space about every 5,292 characters in a long unquoted option value, so the value reaches py-xcore changed. [manual]
- **[P3.16]** [cg-adversarial] `stdata360_handoff.py:279` — Stata's name check accepts the reserved words `_all`, `_skip` and `_cons`; the first two become unusable variables, the third fails late with a misleading message. [manual]
- **[P3.17]** [cg-adversarial] `stdata360.ado:345` — A user frame named like a Stata temporary name (`__000001`) is dropped by Stata when the command ends, and asking for such a name gives a misleading 110. Stata's general behaviour. [advisory]
- **[P3.18]** [cg-adversarial] `stdata360.ado:134` — The handoff check compares version numbers only, so a reinstall with the same number keeps the old Python file. [advisory]

### ✅ Passed

- cg-architecture: no findings. Clean split between Stata (options, messages, codes) and the handoff (library call, copy); placeholders in one place; charter holds.
- cg-performance: no findings.
- Adversarial attacks withstood (evidence): no Python before the frame check; quoted values, spaces, newlines and tabs exact; leading and trailing spaces, control characters, accents, emoji and macro-like text copied exactly; 2,045-byte limit exact; 32-character and non-ASCII names; reserved names `_N`, `in`, `int` and others refused; 5,000 columns mirrored, 5,001 refused cleanly; at Stata's 100-frame limit a clean 8367; every failure left no frame and no state change; `check` changed no `creturn` value and made no network call; works under `quietly`, `capture`, `version 14:`, 25 repeated calls, after `discard`.
- Mutation probes: a handoff whose byte limit was broken in the source copy made the offline tests fail for the right reason (tests use the installed copy). A mutation that stripped spaces was not caught (P2.2).

## Fix record (2026-12-03)

Applied by the orchestrator in one fix pass, then checked by a new full run and a verify review (`2026-12-03-stdata360-installable-pilot-verify-review.md`). "Caught" means the new check was run against a copy of the package with that fix removed on purpose, and it failed at the intended step (copies in `~/temp/stdata360-pilot/orchestrator/mutations/`).

| ID | Status | What was done |
|----|--------|---------------|
| P1.1 | fixed | `macval()` in the dispatcher, in the empty-argument check of `check`, and in `confirm new frame`. New offline scenario passes `` `=filewrite(...)' ``, `$S_DATE` and `` `c(pwd)' `` to `get`, `check` and the dispatcher: no file is written, and the stand-in and `r()` receive the literal text. Caught: without `macval()` the stand-in received `'1'` and `'WB 3 Dec 2026'`. Unit test reads the command file for the `macval` calls. |
| P1.2 | fixed | `check_table` refuses a cell holding NUL (8367, reason `nul_character`). Unit test and offline scenario `nul_cell`. Caught. |
| P1.3 | skipped | Owner decision: how the 5 local `main` commits reach `origin/main`, and the other remote branch. Nothing pushed. Listed in the final report. |
| P1.4 | fixed | Work report: Environment, Constraints check, Remaining uncertainty and Final status written from the new run; deviations in order. |
| P2.1 | fixed | `real_install_files` expands `~`. |
| P2.2 | fixed | New made-up table `tricky_text` (spaces at either end, only spaces, tab, line feed, carriage return, a control character, braces, backtick-quote, double quotes, `$S_DATE`, backslash) in the edge-case loop. Caught: a copy that strips spaces fails. Unit test for the same cells. |
| P2.3 | fixed | Runner docstring and message, `pilot_get_live.do`, `data360_reference.py` help, and README now say "a reference folder of its own, outside the run folder". |
| P2.4 | fixed | "On Windows, use PowerShell" in the help file, README and the command's guidance message. |
| P2.5 | fixed | `.cg-docs/active-state/current.json` updated at the end of the run. |
| P3.1 | fixed | The regression wrapper path is passed in double quotes. The new full run used a run folder with a space. |
| P3.2 | fixed | `copy_table` builds the column list before the `try`; only Stata's copy calls are inside it. |
| P3.3 | fixed | `syntax` runs under `capture noisily`; any syntax error exits with 198. Offline scenario: a word before the comma gives 198. |
| P3.4 | fixed | New stand-in helper drops the last column after a successful copy; the command's own count check gives 8367 with "the copy is incomplete". Caught: without the count check the scenario fails. |
| P3.5 | fixed | `read_table` refuses a table whose row labels are not the plain row numbers (8367, reason `row_labels`). Unit tests (text labels, a named index, numbers starting at 1) and offline scenario `row_labels`. The standalone reference still ignores row labels; with this refusal, such a table never reaches a comparison. |
| P3.6 | fixed | `pilot_guidance.do` stops with the label `precondition_permanent_python_setting` when `python query` does not return 111; README says so. |
| P3.7 | fixed | The runner records the versions of py-xcore, pysdmx, pandas, pyarrow, numpy and httpx in `environment.json` and prints them; README and help list the tested versions. |
| P3.8 | fixed | Help and README: values are passed as text with no Stata macro run; Stata removes outer spaces and one pair of outer double quotes; `r()` holds the values "as passed to py-xcore". |
| P3.9 | fixed | README names the `regression` case as the one exception to "starts outside the repository". |
| P3.10 | fixed | The version comment in the command names all four places; a new unit test checks the help file and manifest too. |
| P3.11 | fixed | The frame-exists message says to drop the frame "from another frame", and only if the user no longer needs it. |
| P3.12 | fixed | `stdata360` with no subcommand says "type stdata360 check or stdata360 get" and gives 198. Offline scenario. |
| P3.13 | skipped | Advisory, owner decision: whether to add CI before the pull request. |
| P3.14 | skipped | Advisory: capturing lessons with `/cg-compound` is a separate step for the owner. |
| P3.15 | fixed | A value longer than 5,000 characters is refused with 198 before Python starts; a 5,000-character value arrives unchanged (offline scenario). |
| P3.16 | fixed | `check_table` refuses `_all`, `_b`, `_coef`, `_cons`, `_n`, `_N`, `_pi`, `_pred`, `_rc`, `_skip`, `byte`, `double`, `float`, `if`, `in`, `int`, `long`, `strL`, `using`, `with` and any `str#`, with reason `invalid_name`. Unit test; offline scenario with a column named `_all`. |
| P3.17 | fixed | `frame()` refuses names that start with two underscores (198). Offline scenario. |
| P3.18 | fixed | Documented for developers in README: raise the version in all four places; restart Stata after a reinstall. The check itself is unchanged (advisory). |

The verify review refined three of these fixes: row numbers with gaps are now accepted (P3.5), the limit is stated as 5,000 bytes (P3.15), and the P1.1, P3.4 and P3.12 tests were strengthened so that each fails without its fix. Final evidence: `~/temp/stdata360-pilot/orchestrator/final gate 2`, 23 outcomes ok.
