# 🧠 Project Brain — Chronological Log

_Generated 2026-12-09 · 19 artifacts (newest first) + 10 roadmap features_

## 2026-12-09

- **[A test that blocks the network with a proxy also blocks Stata's net install from a web address](.cg-docs/solutions/testing-patterns/2026-12-09-network-blocking-proxy-also-blocks-stata-net-install.md)** · `solution` · _—_ · `2026-12-09`
  > The final check of stdata360 PR #5 installs the package from the GitHub raw address of the head commit. Two sessions,…
- **[Building a private Python with uv from Stata safely: own folder, chip type, copies, lock, delete only what you made](.cg-docs/solutions/environment-issues/2026-12-09-safe-private-python-with-uv-from-stata.md)** · `solution` · _—_ · `2026-12-09`
  > The review of `stdata360 setup` found that the first version could: - delete a user's own `python` or `cache` folder …
- **[Commit the closing records inside the pull request, before the final check](.cg-docs/solutions/git-workflows/2026-12-09-closing-records-before-the-final-check.md)** · `solution` · _—_ · `2026-12-09`
  > After stdata360 PR #5 was merged, the plan was still `active`, the roadmap feature `active` and the state file said "…
- **[Mata functions defined in an ado-file vanish after mata clear: use one-line Mata statements](.cg-docs/solutions/environment-issues/2026-12-09-mata-functions-in-ado-files-vanish-after-mata-clear.md)** · `solution` · _—_ · `2026-12-09`
  > `stdata360 check` stopped with `r(3499)` (function not found) after a user typed `mata clear` in the same session. Th…
- **[net install does not copy .sh files: ship a shell script inside the ado-file and test the copy byte for byte](.cg-docs/solutions/build-errors/2026-12-09-ship-a-shell-script-inside-a-stata-ado-file.md)** · `solution` · _—_ · `2026-12-09`
  > `stdata360 setup` runs a POSIX shell script. `net install` does not install `.sh` files, so the script cannot travel …
- **[OneDrive sync can truncate log files that Stata rewrites quickly: run test folders outside OneDrive](.cg-docs/solutions/environment-issues/2026-12-09-onedrive-sync-truncates-stata-test-logs.md)** · `solution` · _—_ · `2026-12-09`
  > In one stdata360 test run, `setup-offline/main` and `main-spaces` failed: the captured message log lost its end, so t…
- **[Set environment settings inside one Stata session from Python, for values a do-file cannot carry](.cg-docs/solutions/testing-patterns/2026-12-09-set-environment-settings-inside-a-stata-session-from-python.md)** · `solution` · _—_ · `2026-12-09`
  > stdata360 tests had to give `STDATA360_HOME` values with a backtick, a double quote, a backslash, a line feed or a ca…
- **[Stata on a Mac can report c\(os\) as Unix: also test c\(machine_type\)](.cg-docs/solutions/environment-issues/2026-12-09-stata-batch-on-mac-reports-unix.md)** · `solution` · _—_ · `2026-12-09`
  > `stdata360 setup` is Mac-only and refused to run (code 8368, "Mac only") in every batch test on a Mac.

## 2026-12-08

- **[Review of stdata360 setup \(feat/stdata360-setup\)](.cg-docs/reviews/2026-12-08-stdata360-setup-review.md)** · `review` · _—_ · `2026-12-08`
  > Six agents covered the ten roles of a full review: adversarial; code quality; testing; architecture with performance;…
- **[stdata360 setup: a private Python with py-xcore 0.7.0, used automatically \(Mac\)](.cg-docs/plans/2026-12-08-stdata360-setup.md)** · `plan` · _completed_ · `2026-12-08`
  > Add `stdata360 setup`, one command that makes a private Python 3.13 with py-xcore 0.7.0 in a folder that stdata360 pi…
- **[stdata360 setup: a private Python with the tested py-xcore, used automatically](.cg-docs/brainstorms/2026-12-08-stdata360-setup.md)** · `brainstorm` · _decided_ · `2026-12-08`
  > <!-- Valid status values: decided, in-progress, abandoned -->

## 2026-12-07

- **[After the pilot: one-command setup first, then an internal test round](.cg-docs/strategy/2026-12-07-post-pilot-setup-first.md)** · `strategy` · _—_ · `2026-12-07`
  > - The first two milestones were done: the Stata to Python check (1 Dec) and the first installable pilot (3 Dec, PR #3…

## 2026-12-03

- **[2026-12-03-stdata360-installable-pilot-review](.cg-docs/reviews/2026-12-03-stdata360-installable-pilot-review.md)** · `review` · _—_ · `2026-12-03`
  > **Review mode**: full (auto-routing: the change adds an install path, a security-risk trigger). Mandatory emphasis: d…
- **[2026-12-03-stdata360-installable-pilot-verify-review](.cg-docs/reviews/2026-12-03-stdata360-installable-pilot-verify-review.md)** · `review` · _—_ · `2026-12-03`
  > **Review mode**: verify, light depth. Two read-only reviewers ran in parallel, as the project's verify mode prescribe…
- **[First installable stdata360 pilot: install, help, check, and one Kenya download](.cg-docs/plans/2026-12-03-stdata360-installable-pilot.md)** · `plan` · _completed_ · `2026-12-03`
  > Give a teammate a Stata package they can install with `net install` and use for one real task: check their setup with…

## 2026-12-01

- **[2026-12-01-verify-stata-python-data360-review](.cg-docs/reviews/2026-12-01-verify-stata-python-data360-review.md)** · `review` · _—_ · `2026-12-01`
  > **Verdict: Request changes.** The test-service run confirms the local Stata-to-Python connection and equality of impo…
- **[2026-12-01-verify-stata-python-data360-verify-review](.cg-docs/reviews/2026-12-01-verify-stata-python-data360-verify-review.md)** · `review` · _—_ · `2026-12-01`
  > Scope: the five implementation, test, and README files in the working tree relative to `134cdf2`, including untracked…
- **[2026-12-01-verify-stata-python-data360-verify-review-2](.cg-docs/reviews/2026-12-01-verify-stata-python-data360-verify-review-2.md)** · `review` · _—_ · `2026-12-01`
  > Scope: `README.md` and the four Data360 test files in the local working tree relative to `134cdf2`. The previous veri…
- **[Verify Stata retrieves Data360 data through Python](.cg-docs/plans/2026-12-01-verify-stata-python-data360.md)** · `plan` · _completed_ · `2026-12-01`
  > Verify that Stata can call the preliminary `py_xcore` client and load the Kenya population series defined by `temp/to…

## Roadmap Features

- **[A series with no data stops with a clear message and its own failure code, and creates no frame](roadmap.json#clear-message-when-a-series-has-no-data)** · `feature` · _idea_ · `—`
  > A series with no data stops with a clear message and its own failure code, and creates no frame
- **[Default frame names in a simple sequence such as data360_1 \(ClickUp 1gar0bkpax5\)](roadmap.json#default-frame-names)** · `feature` · _idea_ · `—`
  > Default frame names in a simple sequence such as data360_1 (ClickUp 1gar0bkpax5)
- **[Verify that Stata calls Python correctly and retrieves the expected Data360 data.](roadmap.json#initial-focus)** · `feature` · _done_ · `—`
  > Verify that Stata calls Python correctly and retrieves the expected Data360 data.
- **[Install, help, setup check, and one Kenya download](roadmap.json#install-help-setup-check-and-one-kenya-download)** · `feature` · _done_ · `—`
  > Install, help, setup check, and one Kenya download
- **[Add light automatic GitHub checks on pull requests, kept loose while the package changes often](roadmap.json#light-automatic-github-checks)** · `feature` · _idea_ · `—`
  > Add light automatic GitHub checks on pull requests, kept loose while the package changes often
- **[One-page tester guide with exact commands for Mac and Windows](roadmap.json#one-page-tester-guide-for-mac-and-windows)** · `feature` · _idea_ · `—`
  > One-page tester guide with exact commands for Mac and Windows
- **[Rewrite the help file once the Python library interface is stable](roadmap.json#rewrite-help-once-the-python-library-is-stable)** · `feature` · _idea_ · `—`
  > Rewrite the help file once the Python library interface is stable
- **[Run py-xcore as a separate program instead of inside Stata, only if stdata360 setup runs into trouble](roadmap.json#run-py-xcore-as-a-separate-program)** · `feature` · _idea_ · `—`
  > Run py-xcore as a separate program instead of inside Stata, only if stdata360 setup runs into trouble
- **[stdata360 setup works on World Bank Windows laptops and leaves an existing Python \(such as Anaconda\) untouched](roadmap.json#setup-works-on-bank-windows-laptops-and-leaves-existing-python-untouched)** · `feature` · _idea_ · `—`
  > stdata360 setup works on World Bank Windows laptops and leaves an existing Python (such as Anaconda) untouched
- **[stdata360 setup: make a private Python with the tested py-xcore in a folder the package picks, and point Stata to it](roadmap.json#stdata360-setup-command)** · `feature` · _done_ · `—`
  > stdata360 setup: make a private Python with the tested py-xcore in a folder the package picks, and point Stata to it
