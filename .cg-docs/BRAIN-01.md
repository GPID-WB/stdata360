# 🧠 Project Brain — Part 1

_Generated 2026-12-09_

## Stata / Cause / Prevention

_Keywords: `stata` · `cause` · `prevention`_ · 9 entities

- **[Review of stdata360 setup \(feat/stdata360-setup\)](.cg-docs/reviews/2026-12-08-stdata360-setup-review.md)** · `review` · _—_ · `2026-12-08`
  > Six agents covered the ten roles of a full review: adversarial; code quality; testing; architecture with performance;…
- **[net install does not copy .sh files: ship a shell script inside the ado-file and test the copy byte for byte](.cg-docs/solutions/build-errors/2026-12-09-ship-a-shell-script-inside-a-stata-ado-file.md)** · `solution` · _—_ · `2026-12-09`
  > `stdata360 setup` runs a POSIX shell script. `net install` does not install `.sh` files, so the script cannot travel …
- **[Mata functions defined in an ado-file vanish after mata clear: use one-line Mata statements](.cg-docs/solutions/environment-issues/2026-12-09-mata-functions-in-ado-files-vanish-after-mata-clear.md)** · `solution` · _—_ · `2026-12-09`
  > `stdata360 check` stopped with `r(3499)` (function not found) after a user typed `mata clear` in the same session. Th…
- **[OneDrive sync can truncate log files that Stata rewrites quickly: run test folders outside OneDrive](.cg-docs/solutions/environment-issues/2026-12-09-onedrive-sync-truncates-stata-test-logs.md)** · `solution` · _—_ · `2026-12-09`
  > In one stdata360 test run, `setup-offline/main` and `main-spaces` failed: the captured message log lost its end, so t…
- **[Building a private Python with uv from Stata safely: own folder, chip type, copies, lock, delete only what you made](.cg-docs/solutions/environment-issues/2026-12-09-safe-private-python-with-uv-from-stata.md)** · `solution` · _—_ · `2026-12-09`
  > The review of `stdata360 setup` found that the first version could: - delete a user's own `python` or `cache` folder …
- **[Stata on a Mac can report c\(os\) as Unix: also test c\(machine_type\)](.cg-docs/solutions/environment-issues/2026-12-09-stata-batch-on-mac-reports-unix.md)** · `solution` · _—_ · `2026-12-09`
  > `stdata360 setup` is Mac-only and refused to run (code 8368, "Mac only") in every batch test on a Mac.
- **[Commit the closing records inside the pull request, before the final check](.cg-docs/solutions/git-workflows/2026-12-09-closing-records-before-the-final-check.md)** · `solution` · _—_ · `2026-12-09`
  > After stdata360 PR #5 was merged, the plan was still `active`, the roadmap feature `active` and the state file said "…
- **[A test that blocks the network with a proxy also blocks Stata's net install from a web address](.cg-docs/solutions/testing-patterns/2026-12-09-network-blocking-proxy-also-blocks-stata-net-install.md)** · `solution` · _—_ · `2026-12-09`
  > The final check of stdata360 PR #5 installs the package from the GitHub raw address of the head commit. Two sessions,…
- **[Set environment settings inside one Stata session from Python, for values a do-file cannot carry](.cg-docs/solutions/testing-patterns/2026-12-09-set-environment-settings-inside-a-stata-session-from-python.md)** · `solution` · _—_ · `2026-12-09`
  > stdata360 tests had to give `STDATA360_HOME` values with a backtick, a double quote, a backslash, a line feed or a ca…

## Python / Stata / Setup

_Keywords: `python` · `stata` · `setup`_ · 5 entities

- **[Verify that Stata calls Python correctly and retrieves the expected Data360 data.](roadmap.json#initial-focus)** · `feature` · _done_ · `—`
  > Verify that Stata calls Python correctly and retrieves the expected Data360 data.
- **[stdata360 setup: make a private Python with the tested py-xcore in a folder the package picks, and point Stata to it](roadmap.json#stdata360-setup-command)** · `feature` · _done_ · `—`
  > stdata360 setup: make a private Python with the tested py-xcore in a folder the package picks, and point Stata to it
- **[stdata360 setup works on World Bank Windows laptops and leaves an existing Python \(such as Anaconda\) untouched](roadmap.json#setup-works-on-bank-windows-laptops-and-leaves-existing-python-untouched)** · `feature` · _idea_ · `—`
  > stdata360 setup works on World Bank Windows laptops and leaves an existing Python (such as Anaconda) untouched
- **[One-page tester guide with exact commands for Mac and Windows](roadmap.json#one-page-tester-guide-for-mac-and-windows)** · `feature` · _idea_ · `—`
  > One-page tester guide with exact commands for Mac and Windows
- **[Run py-xcore as a separate program instead of inside Stata, only if stdata360 setup runs into trouble](roadmap.json#run-py-xcore-as-a-separate-program)** · `feature` · _idea_ · `—`
  > Run py-xcore as a separate program instead of inside Stata, only if stdata360 setup runs into trouble

## Verification / Fix / Verify_Data360.Do

_Keywords: `verification` · `fix` · `verify_data360.do`_ · 3 entities

- **[2026-12-01-verify-stata-python-data360-review](.cg-docs/reviews/2026-12-01-verify-stata-python-data360-review.md)** · `review` · _—_ · `2026-12-01`
  > **Verdict: Request changes.** The test-service run confirms the local Stata-to-Python connection and equality of impo…
- **[2026-12-01-verify-stata-python-data360-verify-review-2](.cg-docs/reviews/2026-12-01-verify-stata-python-data360-verify-review-2.md)** · `review` · _—_ · `2026-12-01`
  > Scope: `README.md` and the four Data360 test files in the local working tree relative to `134cdf2`. The previous veri…
- **[2026-12-01-verify-stata-python-data360-verify-review](.cg-docs/reviews/2026-12-01-verify-stata-python-data360-verify-review.md)** · `review` · _—_ · `2026-12-01`
  > Scope: the five implementation, test, and README files in the working tree relative to `134cdf2`, including untracked…
