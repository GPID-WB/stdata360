---
date: 2026-12-03
depth: light
parent-review: .cg-docs/reviews/2026-12-03-stdata360-installable-pilot-review.md
type: verification
findings:
  P2.1: fixed
  P3.1: fixed
  P3.2: fixed
  P3.3: fixed
  P3.4: fixed
  P3.5: fixed
---

# Verify review: First installable stdata360 pilot

**Review mode**: verify, light depth. Two read-only reviewers ran in parallel, as the project's verify mode prescribes: code quality, and testing. Each received the parent review's `fixed` list and its suppression rules: P0 and P1 always reported; P2 and P3 suppressed only inside a block listed as fixed; cross-file breakage always reported; when in doubt, report. Probes stayed in `~/temp/stdata360-pilot/verify-review/`. No request reached Data360, ClickUp or GitHub.

**Result**: every fix in the parent review holds. Six new findings (P0: 0, P1: 0, P2: 1, P3: 5): two gaps in the fixes themselves and four tests that could pass without their fix. All six were fixed in the same session, each new test was shown to fail when its fix was removed, and the full evidence was run again afterwards.

## Findings

### P2 — IMPORTANT

- **[P2.1]** [cg-testing] `tests/pilot_get_offline.do:282` — The dispatcher's macro-text call could not fail for the reason it claimed: the dispatcher cuts its first word at the comma, so the `filewrite` text never arrived whole. Removing `macval()` from the dispatcher's error message passed every check.
  **Fix applied**: a subcommand made of macro text with no comma (an escaped `c(pwd)`), with its message logged directly and read by Python, which requires the literal text in the message. The unit test now requires all four uses of the subcommand word to go through `macval()`. Caught: with `macval()` removed from the message, the check fails.

### P3 — MINOR

- **[P3.1]** [cg-code-quality] `stdata360_handoff.py:259-262` — The row-label refusal also refused a valid table whose row numbers have gaps. pysdmx's reader drops rows marked as deleted (`ACTION` `D`) without numbering the others again, so py-xcore can return the row numbers 0 and 2.
  **Fix applied**: row labels count as plain row numbers when they have no name, one level, whole numbers, each once, in increasing order; gaps are allowed. Named, text, repeated or reordered labels are still refused. New unit tests: gaps and a start at 1 are accepted; a table read by the real pysdmx reader after a deleted row is accepted with the right rows. The message, help file and README now say "row labels that are not plain row numbers".
- **[P3.2]** [cg-code-quality] `stdata360.ado:341-343`, `stdata360.sthlp`, `README.md` — The length limit counts bytes, but the message and the documents said "5,000 characters".
  **Fix applied**: "5,000 bytes" in the message, help file and README, with a plain note that an accented letter takes two bytes or more. New offline line: 2,501 accented letters (5,002 bytes) give 198. Caught: a copy that counts characters fails it.
- **[P3.3]** [cg-testing] `tests/pilot_get_offline.do:276` — No call put macro text in `frame()`; removing `macval()` from `confirm new frame` passed the offline case (only a source-text unit test caught it).
  **Fix applied**: a `get` call with the escaped `filewrite` text in `frame()` must give 198 and write no file. Caught: without `macval()` the probe file is written.
- **[P3.4]** [cg-testing] `tests/pilot_get_offline.do:332` — The no-subcommand check told the two messages apart only by a capital letter.
  **Fix applied**: the check requires the full message `stdata360: type stdata360 check or stdata360 get.` Caught: with the dedicated branch removed and the general message in lower case, the check fails.
- **[P3.5]** [cg-testing] `tests/pilot_stubs.py:206`, `tests/pilot_get_offline.do:417` — The incomplete-copy scenario dropped only a column, so a count check that compared columns only passed.
  **Fix applied**: the stand-in helper takes `column` or `row`; a second scenario drops the last row after the copy and requires "2 rows and 4 columns" in the message. Caught: a columns-only count check fails it.

## Verified fixed (parent review)

Both reviewers checked these by reading the code and running probes, mutations or the offline case: P1.1 (now including the dispatcher message and `frame()` paths), P1.2, P2.1, P2.2, P2.4, P3.1, P3.2, P3.3, P3.4 (now rows and columns), P3.5 (now with gaps allowed), P3.6, P3.7, P3.10, P3.11, P3.12, P3.15, P3.16 (including `str#`), P3.17. No path was found that gives 7102 where 8367 is documented. Real SDMX column names such as `REF_AREA` and `OBS_VALUE` are not refused.

## Mutation results

Each line: one fix removed in a throwaway copy, and where the offline case then failed. Copies under `~/temp/stdata360-pilot/orchestrator/mutations/`, `mutations-2/` and `verify-review/testing/`.

| Fix removed | Failed at |
|-------------|-----------|
| `macval()` in the dispatcher's `get` call | literal-request check: the stand-in received `'1'` and `'WB 3 Dec 2026'` |
| `macval()` in the dispatcher's `check` call | probe file written |
| `macval()` in the dispatcher's message | literal-message check |
| `macval()` in `confirm new frame` | probe file written |
| `capture` on `syntax` | stray word gave 101 |
| no-subcommand branch, message in lower case | full-message check |
| 5,000 limit | 5,001-byte value accepted |
| limit counted in characters | 2,501 accented letters accepted |
| `__` check | `frame(__pilot)` accepted |
| reserved names, `str#` rule | `reserved_name` scenario; unit tests |
| NUL refusal | `nul_cell` scenario; unit test |
| row-label check | `row_labels` scenario; unit tests |
| count check | `incomplete` scenario (column short) |
| count check on columns only | `incomplete` scenario (row short) |
| copy that strips spaces | `tricky_text` scenario |
| version in help file or manifest | unit test |

## Cleanup and reproducibility

Each scenario runs in a fresh Stata session, so a failure leaves no patch or frame for the next one. The unit tests use `patch` context managers. After every run, `git status` was unchanged and `tests/` held no `__pycache__`.
