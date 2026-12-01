# Work report: Verify Stata retrieves Data360 data through Python

- Plan: `.cg-docs/plans/2026-12-01-verify-stata-python-data360.md`
- Active deviation policy: `ask`; no runtime override.

## Run: 2026-12-01

- Plan validation passed. No roadmap feature matched the saved plan path.
- Completed steps: 1. Standalone Python reference; 2. Stata live comparison and controlled client failure. Both completed on 2026-12-01.
- Deviations: none.
- Accepted exceptions: none.

| Evidence | Check | Status |
|---|---|---|
| V1 | Standalone Data360 query and reference rows | Passed: 2 flows listed, including `DF_WDI_POPULATION`; 36 unique annual rows (2015-2050), with positive finite values and matching series dimensions. |
| V2 | Fresh Stata run matches the same-run reference | Passed: Stata matched the Python environment and all 36 year/value pairs exactly. Six bad references returned nonzero status and preserved data in memory. |
| V3 | Controlled client error is visible and publishes nothing | Passed: Stata reported the controlled exception and `r(7102)`. The test client closed, no CSV was published, and an independent offline run preserved the data in memory. |

## Constraints check

- C1: passed. The Stata test calls `py_xcore` for the live requests; Stata itself makes no web request, and the offline check uses only the test client.
- C2: passed. The example was not edited. The test uses a same-run reference, not fixed population values. No reference data are in Git.

## Remaining uncertainty

This run verifies the test service and the local Stata/Python environment. It does not verify the production service. The editor diagnostics tool (`get_errors`) was unavailable; the touched do-file and its Python block were executed in native Stata.

## Standalone reference

- Python: project `.venv/bin/python`, version 3.13.13. Client: `py-xcore` 0.6.0, imported from the same `.venv`.
- Executed the Python blocks in `temp/toy-example.qmd` without rendering, with the close block in `finally`. Request: `https://idpms-qa.worldbank.org/disseminate/sdmx`, `WB.DEC`, `DF_WDI_POPULATION`, key `KEN.POP._T._T._T.PS.A`, `start_period="2015"`.
- `TIME_PERIOD` and `OBS_VALUE` were strings in the returned table. Saved original values (no rounding), sorted by year, under `year,population` in the run-specific `reference.csv`. The companion `reference.json` recorded Python version and prefix and client version and module path. Both files are outside Git, in the run folder `stdata360-verify-Nqnxer` under the OneDrive `Documents/temp` folder.

## Repeat the check

Use a fresh run folder, a compatible Stata and Python installation, and the installed `py_xcore` client. In Python, run the example's create, list, and query blocks (run `client.close()` in `finally`). Confirm the flow exists and check the returned series and values as described in Step 1. To save the reference and its environment identity, use this with the validated `df` in the same Python process:

```python
import json
import sys
from importlib.metadata import version
from pathlib import Path

import py_xcore

reference = Path(input("Path to reference.csv in the fresh run folder: "))
df[["TIME_PERIOD", "OBS_VALUE"]].sort_values("TIME_PERIOD").to_csv(
    reference, header=["year", "population"], index=False, mode="x"
)
identity = {
    "python": sys.version.split()[0],
    "prefix": sys.prefix,
    "client": version("py-xcore"),
    "module": str(Path(py_xcore.__file__).resolve()),
}
reference.with_suffix(".json").write_text(json.dumps(identity) + "\n", encoding="utf-8")
```

From the project root in a fresh Stata session, run `python set exec .venv/bin/python` (or select the Python used above) and `do tests/verify_data360.do "<run folder>/reference.csv"`. Expect the controlled exception, a PASS for the offline check, and a PASS with the live row count. Run `do tests/verify_data360.do offline` to test only the error path, without the service or reference files.

## Test notes

- Red phase: the offline assertion returned `r(9)` because the retrieval function did not yet exist and the controlled failure was not reached.
- The first live attempt exposed that Stata's `asdouble` option did not promote integer columns. Explicitly converted `population` to double and reran both positive checks successfully (do-file return code `0`).
- Bad references: skipped year, duplicate year, missing population, zero population, changed population, and shorter series. Each returned a nonzero code; the changed population produced one reported mismatch. Stata preserved the dataset in memory in all six cases.

## Final status

`completed`: V1, V2, and V3 passed without exceptions.

The user confirmed that this plan completes `initial-focus`. The roadmap agent linked the plan and marked the feature and milestone `verify-that-stata-calls-python` done. Both statuses and the link were verified.
