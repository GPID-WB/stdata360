---
date: 2026-12-09
title: "A test that blocks the network with a proxy also blocks Stata's net install from a web address"
category: "testing-patterns"
language: "Stata"
tags: [stata, net-install, proxy, offline-tests, https_proxy, github-raw, test-runner]
root-cause: "Stata's net install obeys the https_proxy/all_proxy environment settings that the test set to make other downloads fail"
severity: "P2"
---

# A test that blocks the network with a proxy also blocks Stata's net install from a web address

## Problem
The final check of stdata360 PR #5 installs the package from the GitHub raw address of the head commit. Two sessions, `setup-offline/uv-unavailable` and `switch/get-switch`, failed with `r(677)` (remote connection failed) at `net install`, twice in a row. Every earlier run passed, because it installed from a local folder.

## Root Cause
To test "no uv can be downloaded" and "the download fails" without the network, the runner gives those sessions `https_proxy`, `HTTPS_PROXY`, `all_proxy`, `ALL_PROXY` = `http://127.0.0.1:9` (a closed port) and empties `no_proxy`. Stata's own `net install` honours these settings too, so it could not reach GitHub either. The package's code never ran.

## Solution
In `tests/run_pilot_checks.py`, when the install source is a web address, the runner first downloads the same package files (manifest, `stata.toc`, every `f` line) into a local folder with Python, then gives only the network-blocking sessions that folder as their source:

```python
def offline_source(ctx: Context, folder: Path) -> str | None:
    if not ctx.source_is_web:
        return None
    return str(copy_source(ctx, folder / "source-offline"))
...
Session("get-switch", "pilot_switch.do", "get_switch", python="unsupported",
        private="ready", source=source_no_network, environment=NO_NETWORK),
```

All other sessions still install from GitHub. The PR comment states which sessions used the byte-identical copy.

## Prevention
- Any session that blocks the network must not also depend on the network for its own setup (install, fixtures). Install first, or install from a local copy.
- Run the "installed from the web" variant of the suite before the day it is needed for a merge: folder-source runs hide this class of failure.
- Do not exempt the package host through `no_proxy`: the code under test could then reach that host too, and the test would stop proving "offline".

## Related
- `.cg-docs/work-reports/2026-12-08-stdata360-setup.md`, decision D42
- [OneDrive sync truncates Stata test logs](../environment-issues/2026-12-09-onedrive-sync-truncates-stata-test-logs.md)
