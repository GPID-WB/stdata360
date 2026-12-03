# Work report: First installable stdata360 pilot

- Plan: `.cg-docs/plans/2026-12-03-stdata360-installable-pilot.md`
- Stored deviation policy: `ask`.
- Runtime override for this run: `autonomous`. The project owner instructed on 2026-12-03: run all phases end to end, do not pause unless an irreversible action needs approval, and report every decision with its criteria at the end. Deviations are therefore decided, recorded here, and listed in the final report. Irreversible or outward-facing actions (a push, a pull request, ClickUp or GitHub items) still wait for approval.
- Branch: `feat/stdata360-installable-pilot` (created from `main` on 2026-12-03). Nothing is committed or pushed by this run.
- Task folder for run folders, test environments and logs, outside the repository: `~/temp/stdata360-pilot/`.

## Run: 2026-12-03

- Plan validation passed (`cg-render-artifact --validate-only`).
- Roadmap feature `install-help-setup-check-and-one-kenya-download` set to `active`.

### Completed steps

- Step 4, Python half (standalone reference saves the complete table): done 2026-12-03, by a parallel builder.
- Step 1 (package skeleton, clean install, test runner): done 2026-12-03.
- Step 2 (`stdata360 check` and setup guidance): done 2026-12-03.
- Step 5, documentation part (help file, README, help checks): done 2026-12-03; install case passed with the help checks (run folder `~/temp/stdata360-pilot/docs/install-2`).
- Step 3 (`stdata360 get` and safe failure) and Step 4, Stata half (live comparison): done 2026-12-03.
- **Phase 2 complete 2026-12-03.** Evidence gate: an orchestrator run in a fresh folder (`~/temp/stdata360-pilot/orchestrator/final-gate`) with a new same-run reference made at about 22:10 UTC (`orchestrator/final reference`, path with a space) ran every case: 23 outcomes ok, runner exit 0. The 62 unit tests passed. Constraint checks C1 to C4 by search of the package files: no setting, web, shell or install command; the handoff imports only the standard library, `sfi`, `py_xcore` and `pysdmx`; no `replace` option.
- **Review and fix pass 2026-12-03.** Full review (27 findings: `.cg-docs/reviews/2026-12-03-stdata360-installable-pilot-review.md`). 24 fixed, 3 left for the owner (P1.3, P3.13, P3.14). Four fixes were each removed on purpose in a throwaway copy, and the offline checks failed at the intended step each time (`~/temp/stdata360-pilot/orchestrator/mutations/`). A first rerun (`orchestrator/fix gate`) passed every offline case, but the live case found no reference: the orchestrator had not created the reference folder, which the reference command requires. A second run (`orchestrator/fix gate 2`, reference 22:22 UTC) passed all 23 outcomes.
- **Verify review 2026-12-03** (`.cg-docs/reviews/2026-12-03-stdata360-installable-pilot-verify-review.md`): two reviewers confirmed every fix and found six more gaps (one P2, five P3): row numbers with gaps wrongly refused, the length limit described in characters instead of bytes, and four tests that could pass without their fix. All six were fixed; each new or strengthened test failed when its fix was removed (`orchestrator/mutations-2/`).
- **Final evidence 2026-12-03.** One run of every case, live included, after the last change to any file, in `~/temp/stdata360-pilot/orchestrator/final gate 2` (a name with a space), with a new reference made at 22:38 UTC in `orchestrator/final reference 2`: 23 outcomes ok, runner exit 0, 70 unit tests passed inside the run. This run is the evidence for V1 to V8 and V10 below.
- **Phase 1 complete 2026-12-03.** Evidence gate: V1, V2 and V3 passed in an orchestrator run that was separate from the builder's own run (run folder `~/temp/stdata360-pilot/orchestrator/phase1-gate`, runner exit 0, 16 sessions).

### Decisions

Each entry: what was decided, then the criteria used. "Orchestrator" means the session that coordinated the builders.

**How the run was organized (orchestrator)**

- D1. Run with deviation policy `autonomous` for this run, but still wait for approval before a push, a pull request, or any ClickUp or GitHub item. Criteria: the owner's instruction to finish end to end without pausing except for irreversible actions; a push to a public repository cannot be fully undone.
- D2. Work on a new branch `feat/stdata360-installable-pilot`. The owner's uncommitted README formatting edits stay in the working tree; a backup is in `~/temp/stdata360-pilot/owner-readme-formatting.patch`. Criteria: keep `main` clean; do not discard or commit the owner's own edits without asking.
- D3. Order of work: the Python half of Step 4 ran in parallel with Phase 1 (separate files, no dependency); Phase 2 started only after the Phase 1 evidence gate; inside Phase 2, `get` and the documentation ran in parallel. Criteria: the owner asked for independent work in parallel and dependent work in sequence; `get` builds on the Phase 1 files.
- D4. Each phase gate rests on a run by the orchestrator in its own fresh run folder, not only on the builder's report. Criteria: the evidence gate requires an executed check; an independent rerun catches results that hold only in the builder's folder.
- D5. Added `__pycache__/` and `*.pyc` to `.gitignore`. Criteria: a builder found that a plain test run leaves an untracked cache folder in `tests/`.
- D6. Added terms to `GLOSSARY.md` (batch mode, `stata.toc`, help file, return code, commit, handoff, run folder, pass marker, stand-in, test runner, feature branch, push). Criteria: the owner's standing rule to keep a glossary of new terms.
- D7. When both Phase 2 builders stopped at the usage limit, restarted them on the newly selected model instead of resuming them. The help file and checks left by the stopped documentation builder were kept after a scan for unexpected commands or addresses. The `get` builder had changed no file. Criteria: resumed builders would run on the exhausted model; keeping finished, scanned work saves time.

**Standalone reference (Step 4, Python half)**

- D8. The complete table is saved as `reference.table.json` (column names plus rows; a missing cell is `null`, an empty text is `""`), beside `reference.csv`. The record `reference.json` gains `table_sha256`. Criteria: exact text round trip; missing and empty stay distinct; no clash with the existing record.
- D9. A cell that is not text is refused (`non_text_cell`), not converted. Criteria: the plan forbids rounding and conversion.
- D10. Separate reason codes for different column names and different column order; loader rejections now carry codes (`different_request`, `stale_reference`, and so on) through a subclass of `ValueError`. Criteria: each failure must fail for its own reason; existing callers keep working.
- D11. `save_reference` takes the table as an optional fourth argument, and each loader checks only its own file's checksum. Criteria: the earlier offline check calls it with three arguments and must not change.
- D12. Cells are compared as exact text with no rounding rule. Criteria: the frame holds the library's text unchanged, so exact text equality is the strictest check.

**Phase 1 (package files, runner, `stdata360 check`)**

- D13. Own return codes 8361 to 8367, in the order of the plan's table. Criteria: none appears in Stata's list of official return codes (checked in Stata's own `stata*.key` files); kept together in one program.
- D14. The pilot placeholders (tested py-xcore version, commit and source; service address; supported Python range) live in one Stata program, `stdata360_settings`. Criteria: the Python range must be known before Python starts, so Stata holds it; one place to change later.
- D15. All guidance lines are shown as error text. Criteria: they must still show when `get` runs the check quietly.
- D16. "The Python Stata is using" is the path that `python query` reports. Criteria: it is Stata's own statement and exists before Python starts.
- D17. The library guidance shows the pinned `uv pip install` command from `README.md`; the reinstall guidance shows `net install stdata360, replace from("<folder or web address>")`. Criteria: the command does not know where it was installed from.
- D18. Two guidance sessions beyond the plan's five: Python already started with an unsupported version, and the handoff file missing. Criteria: each covers a message branch that would otherwise go untested.
- D19. Proof that `check` creates no client: counters on the client classes plus a guard that refuses network connections, shown to work at the end of the session. Criteria: the plan asks to prove "no client", which a missing error alone does not show.
- D20. Only planned failures are caught; any other Python error surfaces as Stata's 7102. Criteria: the plan's rule that a defect must not look like a planned failure.
- D21. The runner uses only the Python standard library and `unittest`, not `loguru` and `pytest` as the team Python guide suggests. Criteria: the plan says standard library only, and the existing tests use `unittest`.
- D22. The earlier offline check (V8) runs in batch mode from the repository root, and the runner moves its uniquely named log into the run folder. Criteria: that check must run from the root; the runner then leaves no file in the repository.

**Documentation (Step 5, help file and README)**

- D23. Setup order in the help and README: choose a Python, install py-xcore, start a new Stata session, then `python set exec` (add `permanently` to keep it), then `stdata360 check`. Criteria: the first draft set Python before a restart, which would discard a choice not made permanent; the new order matches the guidance messages.
- D24. The reinstall command everywhere is `net install stdata360, replace from("<folder or web address>")`. Criteria: without `from()` Stata does not know where to install from in a new session; it matches the `handoff_unavailable` message.
- D25. The help states the text limit as 2045 bytes, with a plain explanation of bytes. Criteria: Stata's limit for a fixed text variable is counted in bytes; accented letters take more than one byte.
- D26. A Windows Python path appears in the help and README, marked as never tried. Criteria: most readers use Windows; nothing on Windows has run.
- D27. The help-file check translates the help a second time at a wide line width for the pinned-command checks. Criteria: the 84-character install word breaks at the default width and the break mark defeats the text match; the wide setting applies to one call only and changes no setting.
- D28. The README tells users to keep the live reference in its own new folder, not in the run folder, and not to use the repository as Stata's working folder. Criteria: the runner refuses a run folder that is not empty; Stata would otherwise load the working copy instead of the installed package (plan fact 2).
- D29. The README keeps the owner's own formatting (unwrapped paragraphs, a space after code fence backticks). Criteria: those uncommitted edits are the owner's style.

**Phase 2 (`stdata360 get`)**

- D30. `frame()` is read as text and checked by the command, not by Stata's `name` option type. Criteria: Stata's own checks give 103 or 7 for some invalid names, and the documented code for every invalid name is 198. Side effect: `frame("kenya")` is also accepted.
- D31. Whether a column name is a valid Stata name is decided by Stata's own function (`SFIToolkit.isValidVariableName`). Criteria: Stata's judgement, not a copy of its rules.
- D32. The temporary frame is created only after the download and all checks, so every refusal happens before any frame exists. Criteria: the plan's "publish only when complete".
- D33. Library errors and refusal reasons are printed by Python exactly as the library wrote them; Stata then prints the failure identifier and exits with its code. Criteria: library text stays exact; no quoting problems in Stata's display.
- D34. Stata recounts rows and columns itself after the copy; a mismatch gives 8367. Criteria: the plan asks to confirm the counts before publishing.
- D35. Success line: `stdata360: frame kenya created, 36 rows and 12 columns. Look at it with: frame kenya: list in 1/5`. The frame-exists message suggests `frame drop` only if the user no longer needs that frame. Criteria: tell the user where the data went; never suggest deleting data the user may need.
- D36. The test stand-in and the frame-to-reference comparison live in `tests/pilot_stubs.py`, shared by the offline and live tests. Criteria: one implementation of the comparison for both.
- D37. Two scenarios beyond the plan: a setup failure reached through `get` (frame check first, then 8365), and a unit test that no `python:` line in the command pastes a user value into Python code. Criteria: they test the plan's order of work and its safety rule directly.

**Final evidence (orchestrator)**

- D38. Ran every case, the live one included, in one fresh run folder with a reference path containing a space. Criteria: the completion contract asks for all rows to pass in one run.

**Review**

- D39. Review mode `full`, because the change adds an install path (routing contract: install and update paths are a security-risk class). The ten review roles ran as four parallel reviewers: code quality, architecture and performance; testing, data quality and reproducibility; documentation, version control and past lessons; adversarial. Criteria: every role in the `full` set is covered; four reviewers instead of ten keep the run inside the usage budget that had already stopped two builders once.

**Fix pass after the review (orchestrator)**

- D40. Fix every finding that needs no owner decision, including three marked advisory (P3.5, P3.17, P3.18), and leave P1.3 (unpushed `main` commits), P3.13 (CI) and P3.14 (lessons) to the owner. Criteria: P1 and P2 findings must be fixed before a merge; an advisory finding was fixed only when the fix refuses more input or adds documentation and takes no open decision.
- D41. Column names that Stata reserves are refused (8367, `invalid_name`): `_all`, `_b`, `_coef`, `_cons`, `_n`, `_N`, `_pi`, `_pred`, `_rc`, `_skip`, `byte`, `double`, `float`, `if`, `in`, `int`, `long`, `strL`, `using`, `with`, and any `str` followed by digits. Criteria: Stata's documented list of reserved names; the reviewer showed that Stata's own name check accepts `_all`, `_skip` and `_cons`.
- D42. Text holding a NUL character is refused, not cleaned. Criteria: the plan's rule to refuse what cannot be copied exactly and never alter a value.
- D43. A table whose row labels are anything but the plain row numbers is refused (8367, `row_labels`). Criteria: the same rule; a frame has no place for row labels. The live Kenya table has plain row numbers, so the tested query is not affected (live check passed).
- D44. An option value longer than 5,000 bytes is refused with 198. Criteria: Stata's `syntax` inserts a space at byte 5,292 of a long value; 5,000 is a round limit below that, and a test shows a 5,000-byte value arrives unchanged; real series keys are far shorter.
- D45. A frame name that starts with two underscores is refused with 198. Criteria: Stata uses such names for temporary frames and drops them when a program ends, so the user's frame could vanish.
- D46. Every syntax error gives 198, including a word before the comma. Criteria: the help file documents 198 for every syntax error; Stata's own message is still shown.
- D47. Each important fix was checked by removing it on purpose in a throwaway copy (`macval`, the NUL refusal, the count check, a copy that strips spaces). Criteria: a passing test proves little unless it also fails when the fix is missing.
- D48. The final run used a run folder and a reference folder whose names contain a space. Criteria: it tests the quoting fix (P3.1) and path handling in the same run.
- D49. Each run now records the versions of py-xcore, pysdmx, pandas, pyarrow, numpy and httpx, and the help file and README list the tested ones. Criteria: the all-text table depends on how these libraries build it (P3.7).
- D50. The verify review used the two reviewers that the project's verify mode prescribes (code quality and testing, light depth), with its suppression rules. Criteria: project review rules for a verify pass.
- D51. Row labels count as plain row numbers when they have no name, one level, whole numbers, each once, in increasing order; gaps are allowed. Criteria: pysdmx drops deleted rows without numbering the others again, so such numbers carry no content; any other labels might.
- D52. The length limit is stated in bytes (5,000), in the message, help file and README. Criteria: Stata counts bytes; the help file already uses bytes for the 2045 limit.
- D53. The six verify findings were fixed in the same session, each new test was checked by removing its fix, and the full evidence was run again. Criteria: the review cycle should end with no open finding, and the evidence must come from the final files.

**Publication (orchestrator, after the owner's decisions of 2026-12-03)**

- D54. The five earlier `main` commits went first, in their own pull request #2, merged before the pilot pull request #3; draft #1 was closed with a note and its branch kept. Criteria: the pilot edits files those commits create, so it cannot be merged before them; the owner chose this order; one pull request per ClickUp subtask.
- D55. A full local run on the exact head commit of each pull request counts as its check, and is recorded on GitHub as a commit status (`local/verification`, `local/pilot-checks`). `require_checks` stays `true`. Criteria: the owner's choice; the completion rule asks for a successful check on the latest pull request commit, and a commit status records the result on that exact commit.
- D56. Pull requests are merged with a merge commit, not squashed. Criteria: keep each commit and its message.
- D57. One ClickUp subtask per pull request: the existing "Verify Stata retrieves Data360 data through Python" for #2, and a new "First installable stdata360 pilot" for #3, with the plan steps as a checklist. Criteria: the owner's choice; project rule that every task is a direct subtask of the root; reuse before creating.
- D58. The pilot is five commits: reference table, package (with its help file, which the manifest installs), pilot checks, README, and project records. Criteria: each commit holds one concern, so the pull request is easier to review.
- D59. A "What to expect" note in the help file and README, and a new roadmap milestone `later-improvements` with two ideas: light automatic GitHub checks, and a help rewrite once the Python library is stable. Criteria: the owner's choices; a separate milestone lets the pilot milestone close.
- D60. V9 installed from the GitHub raw address of the exact pushed commit, not the branch name. Criteria: a branch address can be served from a cache for a few minutes; a commit address is exact.

### Deviations

- X1 (Phase 1 builder). One unintended web request: while checking return codes, the builder ran Stata's `search` command, which on this machine also searches stata.com. The request went to `www.stata.com` with the search words only; it did not contact Data360 or GitHub, and nothing was installed or changed. The builder then used Stata's local files instead, and later builders were told not to use `search`.
- X2 (Phase 1 builder). The runner's `--case` option accepts several case names in one call. Impact: none on the plan's commands; it lets one fresh run folder hold all evidence.
- X3 (Phase 2 builder). The text limit is counted in bytes (2045), not characters as the plan says. Impact: stricter for accented text; matches Stata and the help file.
- X4 (Phase 2 builder). `frame(name)` is read as text plus the command's own check (see D30). Impact: behaves as documented; quoted names also accepted.
- X5 (fix pass). New refusals not in the plan, from the review: NUL text, reserved column names and row labels give 8367; values over 5,000 bytes, frame names starting with `__` and a word before the comma give 198 (D41 to D46). Under the stored policy `ask`, a change to the failure rules would have paused for approval; the runtime override `autonomous` applied. Impact: the command refuses more inputs, never fewer; the tested Kenya query is unchanged. Each refusal can be undone separately if the owner prefers. After the verify review, row numbers with gaps are accepted again (D51).

### Accepted exceptions

(None yet.)

### Evidence

| ID | Phase | Check | Status |
|----|-------|-------|--------|
| V1 | 1 | Clean install from a local copy | Passed: sessions started outside the repository; command, help file and handoff resolved inside the throwaway install folder with the same checksums as the source; identical second install returned 0; changed source without `replace` returned 602; uninstall removed all three; source path with spaces passed; a manifest without the handoff and a do-file failing on purpose were both reported as failures; the real install folders held no `stdata360` file before or after. |
| V2 | 1 | `stdata360 check` in the tested environment | Passed: returned Stata 19.5, Python 3.13.13, py-xcore 0.6.0 and the tested commit in `r()`; no client created and no network call (guards proven to work); also passed when Python started before the install; unknown or different commit passed with a warning. |
| V3 | 1 | Five setup problems, each with its own code and guidance | Passed, seven sessions: no Python (8361), Python 3.15.2 not started and started (8362), handoff from another version and handoff missing (8363), library missing (8364), library not 0.6.0 (8365). Each printed its guidance; Python settings, ado-path, system folders, working folder, frames and data signatures were equal before and after. |
| V4 | 2 | Offline `get`: mirror frame; existing frame refused | Passed: a made-up text table became a matching frame (accents, empty cells, 0 rows, a 2045-byte text, quotes in option values, and a table of text a careless copy could change: spaces at the ends, tabs, line breaks, a control character, braces, quotes, `$S_DATE`, backslash, all exact); Stata macro text in option values reached the stand-in and `r()` as literal text and ran nothing; a 5,000-byte value arrived unchanged; row numbers with gaps were accepted (unit test through the real pysdmx reader); the user stayed in the current frame; the stand-in received exactly the expected request; invalid names, missing options, a word before the comma, a 5,001-byte value (plain or accented letters), a `__` frame name, macro text in `frame()` and no subcommand gave 198, and the message for a macro-text subcommand showed the text itself; an existing frame gave 110 with no client and no network call, checked before the setup check. |
| V5 | 2 | Offline safe failure | Passed, each with and without data in memory: two library errors gave 8366 and closed the client; number column, missing cell, 2046-byte text, invalid name, repeated name, NUL text, a column named `_all`, row labels, a copy failing after the first column, and copies that ended one column or one row short gave 8367; a `KeyError` gave 7102, not 8366. Every time: no requested frame, no leftover frame, data signatures, current frame and settings unchanged. Comparison rejections each gave their own reason code. |
| V6 | 2 | Live Kenya frame equals standalone Python | Passed (reference made 22:38 UTC): 36 rows and 12 columns; same request, same Python environment, reference under one hour old, same columns in the same order, every cell equal as exact text; after conversion to numbers, year and population matched (`cf`); a second `get` into the same name gave 110 with no request. |
| V7 | final | Installed help file content | Passed: the help file found inside the throwaway install folder converts to text and contains both subcommands, the Kenya example, every failure identifier with its code, the tested and not-verified versions, and the same pinned commit and source as the installed command. |
| V8 | final | Earlier verification checks still pass | Passed: `tests/verify_data360_offline.do` from the repository root in its own session, and 70 Python unit tests. |
| V9 | final | Clean install from the pushed GitHub branch | Passed: after the owner approved the push, `net install` from `https://raw.githubusercontent.com/GPID-WB/stdata360/9d4ce6f…/` (the pushed head of `feat/stdata360-installable-pilot`) passed the same install assertions as V1, plus the check and offline `get` cases (13 outcomes ok, `~/temp/stdata360-pr/v9-9d4ce6f`). The final run before merge repeats it on the last commit. |
| V10 | final | Versions and unverified list recorded here | Passed: see "Environment" and "Remaining uncertainty" below. |
| V11 | final | Owner opens `help stdata360` in the Stata window (not required) | pending: owner |

### Environment

From `environment.json` of the final run (`orchestrator/final gate 2`):

- Stata: StataNow 19.5 MP, build of 3 June 2026, Unix, Mac (Apple Silicon). `profile.do` ran in every session. No permanent Python setting (`python_exec` and `python_userpath` empty) before and after.
- Tested Python: 3.13.13 in the project's `uv` environment `.venv`, with py-xcore 0.6.0 at commit `02d7589659aec550492b39661c94b267f1db6f85` (from `github.com/tonyfujs/py-xcore`), pysdmx 1.23.0, pandas 3.1.2, pyarrow 25.0.1, numpy 2.5.5, httpx 0.29.0.
- Python without py-xcore (guidance case): Python 3.13 in `~/temp/stdata360-pilot/envs/bare313`. Unsupported Python: 3.15.2 at `/usr/local/bin/python3`.
- Runner: macOS 26.7.3 on arm64, Python 3.13.13.
- Service: the Data360 test service `https://idpms-qa.worldbank.org/disseminate/sdmx`, through py-xcore only.

### Constraints check

| ID | Result | Evidence |
|----|--------|----------|
| C1 | Held | The only web addresses in the command are the two placeholders in `stdata360_settings` (library source, shown in guidance; service address, passed to the library). The handoff imports only the standard library, `sfi`, `py_xcore` and `pysdmx`; no network or process module. Offline cases ran with a guard that refuses network connections; the stand-in counts matched in every scenario. |
| C2 | Held | Neither file builds a query, checks codes or periods, or reads a service response. The handoff passes the four values to `get_data` as received and copies the returned table. |
| C3 | Held | `python set exec`, `net install` and `uv pip install` appear only inside guidance messages, never as commands. Before and after every session: Python settings, search path, system folders, working folder, frames and data unchanged; the user's real install folders held no `stdata360` file before or after. |
| C4 | Held | No `replace` option in the syntax; an existing frame gives 110 before any client exists (V4). |
| C5 | Held | One labelled block of placeholders; py-xcore other than 0.6.0 gives 8365; no service option. |
| C6 | Held | Help file and README each list the three open decisions as placeholders under ClickUp task `1gar0bkp3mc`. |
| C7 | Held | V8 passed; `git status` shows no reference, log or live value in the repository. The earlier offline check is unchanged. |
| C8 | Held | All run folders, references, mutation copies and review probes are under `~/temp/stdata360-pilot/`; the runner refuses a run folder in the repository; `git status` shows no run or log file. The ignored `temp/` folder in the repository predates this work (1 December). |
| C9 | Held | No ClickUp task or GitHub item was created or updated. ClickUp was read once, before planning. |

### Remaining uncertainty

- V11 not run: opening `help stdata360` in the Stata window is for the owner (not required).
- Not verified, as stated in the help file and README: Stata 16, 17 and 18, and Stata 19 without the StataNow updates; editions other than MP; Windows and Linux; Python 3.11, 3.12 and 3.14; Python from Anaconda or the operating system; the production service, other datasets and frequencies; pressing Break during a download.
- Library versions other than those listed under Environment may build the table differently.
- The 5,000-byte limit and the list of reserved names were checked on Stata 19.5 only.
- The live result can change with the service's data; the pilot checks equality with a reference made in the same hour, not fixed numbers.

### Accepted exceptions

None. Every required evidence row passed.

### Final status

Completed 2026-12-03. Every required evidence row (V1 to V10) passed through executed checks; V11 is optional and left to the owner. Review findings left to the owner were decided: P1.3 by pull request #2, P3.13 by the backlog item for light automatic checks; P3.14 (capturing lessons) remains for the owner. The plan is `completed`, and the roadmap feature and milestone are `done`. Pull request #3 and ClickUp subtask `1gar0bkp6p0` carry the merge evidence.
