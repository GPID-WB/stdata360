# stdata360

`stdata360` is a Stata package in development for downloading data from the World Bank's Data360 platform. Stata calls a separate Python package that handles requests to Data360.

## What this pilot is

This is a pilot: a first version for colleagues to try. It is not a release. It has two commands:

- `stdata360 check` looks at your setup: Stata, the Python that Stata uses, and the Python library `py-xcore` (reusable Python code that you install into that Python). It contacts no service.
- `stdata360 get` downloads one table from Data360 into a new frame. A frame is a separate table in Stata memory. It sits beside the data you already have open and does not replace them.

The pilot runs only with `py-xcore` 0.6.0 and only against the Data360 test service, `https://idpms-qa.worldbank.org/disseminate/sdmx`. A test service is a version of the service kept for trials. It is not the production service that the public uses. Only `py-xcore` contacts Data360; Stata never does. `stdata360` installs nothing and changes no setting. You need access to the test service and to the library's GitHub repository.

**What to expect.** This version follows `py-xcore`, which is still in development. When the library becomes stable, `stdata360` will change too: its commands, options, stored results and the layout of the frame may all change, and do-files written for this version may need changes. After each update, read `help stdata360` again. What you can rely on now is `stdata360 check` and the Kenya example. Other queries may work but have not been tested. Please tell us what you try and what fails: see [If something fails](#if-something-fails).

## Install

In Stata, install from a local copy of this repository (the project folder). Use the full path of the folder:

``` stata
net install stdata360, from("/full/path/to/stdata360")
```

Or install from GitHub:

``` stata
net install stdata360, from("https://raw.githubusercontent.com/GPID-WB/stdata360/main")
```

The GitHub address works only once the pilot is merged into `main`, the main version of the project on GitHub. Until then, install from a local copy.

`net install` copies three files into Stata's folder for added commands: the command, the help file, and a small Python file that passes data between Stata and `py-xcore`. To install a newer version over an older one, add `replace` to the same command, then restart Stata. Do not run the package with Stata's working folder set to the repository: Stata would then use the files there instead of the installed ones.

To remove the package:

``` stata
ado uninstall stdata360
```

The full help is in Stata: `help stdata360`.

## Setup

You do these steps yourself, once.

1. Get a Python 3.11 to 3.14. Python 3.13 is the tested version. One way uses `uv`, a separate tool that installs Python and Python libraries. Type its commands in a terminal, not in Stata:

   ``` sh
   uv venv --python 3.13 "/full/path/to/new-folder"
   ```

   The Python is then `/full/path/to/new-folder/bin/python` (on Windows, `\Scripts\python.exe` instead of `/bin/python`).

2. Install the tested `py-xcore` into that Python, in the terminal. On Windows, use PowerShell: the Command Prompt does not understand the single quotes.

   ``` sh
   uv pip install --python "/full/path/to/new-folder/bin/python" 'py-xcore @ git+https://github.com/tonyfujs/py-xcore@02d7589659aec550492b39661c94b267f1db6f85'
   ```

   The long code at the end is a commit: one exact saved version of the library's code.

3. Start a new Stata session, point Stata to that Python, and check the setup:

   ``` stata
   python set exec "/full/path/to/new-folder/bin/python"
   stdata360 check
   ```

   Add `, permanently` to the first line if Stata should remember the choice; otherwise type that line again in each new session. Stata cannot switch Python once Python has started in a session, so do this in a new session. When the report ends with "The setup is ready", you can download. If something is missing, `stdata360 check` says what it found, what is needed, and the exact command to type next.

The Windows commands and paths in this file have not been run on Windows.

## Usage

``` stata
stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(kenya)
```

This downloads Kenya's total population, yearly, from 2015, into a new frame named `kenya`. All five options are required, and there are no others. It is the only tested query.

You stay in your current frame. To look at the result, type `frame kenya: list TIME_PERIOD OBS_VALUE in 1/5`, or move to the new frame with `frame change kenya`.

Every column arrives as text (string variables). To use the year and the value as numbers:

``` stata
frame kenya: destring TIME_PERIOD OBS_VALUE, replace
```

On 3 December 2026 the test service returned 36 rows and 12 columns for this query: `REF_AREA`, `INDICATOR`, `SEX`, `AGE`, `URBANIZATION`, `UNIT_MEASURE`, `FREQ`, `TIME_PERIOD`, `OBS_VALUE`, `UNIT_MULT`, `OBS_STATUS` and `DECIMALS`. The data can change, so do not count on these numbers.

`stdata360 get` never overwrites a frame. To run it again, first drop the frame from another frame: `frame drop kenya`. Both commands store their results in `r()`; `help stdata360` lists them.

## If something fails

Each planned failure shows a message and stops with its own return code, the number Stata shows as `r(#)`. After any failure nothing is left behind: no new frame, and your data, frames and settings are as before.

| Code | Name | Meaning |
|------|------|---------|
| 198 | `syntax` | A subcommand or option is missing or not valid, a word comes before the comma, a value is longer than 5,000 bytes (a letter with an accent takes two or more), or the frame name is not a valid Stata name or starts with two underscores. |
| 110 | `frame_exists` | The frame already exists. Nothing is downloaded. |
| 8361 | `python_unavailable` | Stata finds no Python. |
| 8362 | `python_unsupported` | The Python that Stata uses is not 3.11 to 3.14. |
| 8363 | `handoff_unavailable` | The package's own Python file cannot be loaded, or is from another version. Install again with `replace` and restart Stata. |
| 8364 | `pyxcore_missing` | `py-xcore` is not installed in the Python that Stata uses. |
| 8365 | `pyxcore_untested` | `py-xcore` is installed but is not version 0.6.0. |
| 8366 | `download_failed` | The library reported an error. Its own error type and message are shown. |
| 8367 | `transfer_failed` | The table could not be copied exactly: a column that is not text, a missing cell, a text longer than 2045 bytes, a text with a NUL character (an invisible character with code 0), a column name that is not valid, reserved by Stata (such as `_all`) or repeated, row labels that are not plain row numbers, or a copy that failed or came out incomplete. |
| 7102 | (none) | Stata's own code for an unexpected Python error. This is a defect: please report it. |

For codes 8361 to 8365, the message gives the exact command to type next. Report problems as an issue in [GPID-WB/stdata360](https://github.com/GPID-WB/stdata360/issues). Include the command, the full message, and the report from `stdata360 check`. Do not include passwords or access tokens.

## Pilot limits

- Text columns only. A table with anything else is refused with code 8367. Nothing is renamed or converted.
- One tested query, the Kenya example. Other values are passed to the library as text, with no Stata macro in them run, but have not been tested. As with any Stata option, spaces at the ends of a value and one pair of double quotes around it are removed first. Each value can hold at most 5,000 bytes; a plain letter takes one byte, a letter with an accent two or more.
- No `stdata360 list`, no end period, no `replace` option, and no choice of service.
- No metadata: the source, units and variable labels are not transferred.

## Tested and not verified versions

Tested together: StataNow 19.5 MP (build of 3 June 2026) on macOS, Apple Silicon; Python 3.13.13 in a `uv` environment; `py-xcore` 0.6.0 at commit `02d7589659aec550492b39661c94b267f1db6f85`, installed from `https://github.com/tonyfujs/py-xcore`, with pysdmx 1.23.0, pandas 3.1.2, pyarrow 25.0.1, numpy 2.5.5 and httpx 0.29.0; the Data360 test service. Other versions of these libraries may return the table differently and have not been tested.

Not verified:

- Stata 16, 17, 18, and Stata 19 without the StataNow updates. Stata 16 is the stated minimum.
- Stata editions other than MP.
- Windows and Linux.
- Python 3.11, 3.12 and 3.14. They are inside the range the library declares, but have not been run.
- Python from Anaconda or from the operating system.
- The production service, other datasets and other frequencies.
- Pressing Break during a download.
- Opening `help stdata360` in the Stata window.

## Open decisions

Three decisions are still open with the project team. The pilot does not take them. For each one it uses a placeholder, a stand-in value that a later version may change:

1. The installable Python release. Placeholder: the tested commit of `py-xcore` 0.6.0 from `tonyfujs/py-xcore`. The library's own description names `WB-DECIS/py-xcore` as its home; which of the two is the release source is part of this decision.
2. The production service settings. Placeholder: the test service address only, with no option to change it.
3. How library errors are shown. Placeholder: Stata shows the library's own error type and message under one code, 8366 (`download_failed`), and does not translate them.

## Run the pilot checks

This is for people who work on the package. The test runner `tests/run_pilot_checks.py` starts each check in a fresh Stata session in batch mode (Stata run from the terminal, with no windows). Each session starts outside the repository, installs the package into a throwaway folder, and changes no permanent Stata or Python setting. The one exception is the `regression` case: it reruns the earlier checks, which must start in the repository root, and then moves its log into the run folder. It needs the test environment `.venv` from the next section. From the project root:

``` sh
.venv/bin/python -B tests/run_pilot_checks.py --case install check guidance --stata "/Applications/StataNow/StataMP.app/Contents/MacOS/stata-mp" --python .venv/bin/python --bare-python "/path/to/python-without-py-xcore" --unsupported-python "/path/to/python-3.15" --run-dir "/path/to/new-run-folder"
```

- `--case`: one or more of `install`, `check`, `guidance`, `get-offline`, `get-live`, `regression`, or `all`.
- `--stata`: the Stata program that runs in batch mode. The path above is an example for StataNow MP on macOS.
- `--python`: the tested Python, with `py-xcore` 0.6.0.
- `--run-dir`: a new empty folder outside the repository. The runner refuses any other folder. Use a new folder for every run.
- `--source`: the folder or web address to install from. The default is this repository.
- `--bare-python` and `--unsupported-python`: a supported Python without `py-xcore`, and a Python outside 3.11 to 3.14. The `guidance` case needs both. It also needs a Stata with no permanent Python setting (one saved with `python set exec ..., permanently`); otherwise it stops with the label `precondition_permanent_python_setting`.
- `--live` and `--reference`: see below.

The runner prints one line per check (`ok` or `NOT ok`) and a last line that starts with `RESULT:`. Trust these lines, not Stata: batch Stata reports success even when a do-file fails. The run folder keeps the logs, `results.json` and `environment.json`, which also records the versions of `py-xcore`, pysdmx, pandas, pyarrow, numpy and httpx in the tested Python. The `-B` stops Python from writing cache files into the repository.

When you change the package, raise its version in all four places that hold it: the `*!` line of `stdata360.ado`, `HANDOFF_VERSION` in `stdata360_handoff.py`, the `*!` line of `stdata360.sthlp`, and the description in `stdata360.pkg`. A unit test checks that the four agree. `stdata360 check` compares only these numbers, so it cannot tell two copies with the same number apart. Python also keeps the file it loaded until Stata closes, so restart Stata after every reinstall.

The live case `get-live` contacts the test service. It runs only with `--live`, and it needs a fresh reference: make one with the reference command in the next section, within the hour before, in its own new folder outside the repository. Do not put it in the run folder, which must be empty when the runner starts. Then pass it with `--reference`:

``` sh
.venv/bin/python -B tests/run_pilot_checks.py --case get-live --live --reference "/path/to/reference-folder/reference.csv" --stata "/Applications/StataNow/StataMP.app/Contents/MacOS/stata-mp" --python .venv/bin/python --run-dir "/path/to/new-run-folder"
```

Delete the run folder when you no longer need it. Do not commit it.

## Verify the Data360 connection

Use Stata with Python integration and Python 3.13 (tested with 3.13.13). From the project root, create a test environment with `uv` and install the tested revision of the separate client. You need access to its GitHub repository:

``` sh
uv venv --python 3.13 .venv
uv pip install --python .venv/bin/python 'py-xcore @ git+https://github.com/tonyfujs/py-xcore@02d7589659aec550492b39661c94b267f1db6f85'
```

On Windows, run these commands in PowerShell:

``` powershell
uv venv --python 3.13 .venv
uv pip install --python .venv\Scripts\python.exe 'py-xcore @ git+https://github.com/tonyfujs/py-xcore@02d7589659aec550492b39661c94b267f1db6f85'
```

In a fresh Stata session, from the project root, select that interpreter (`.venv/Scripts/python.exe` on Windows) and run the offline checks:

``` stata
python set exec .venv/bin/python
do tests/verify_data360_offline.do
```

The offline test uses made-up data. Expect controlled errors followed by a final PASS. It checks successful transfer, a change too small for Stata to detect after rounding, a missing year, and missing or wrong series labels. The Python checks also run offline:

``` sh
.venv/bin/python -m unittest discover -s tests -v
```

``` powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
```

For the live check, use the shell to run the reference command with the same Python. Create a new reference folder outside the repository first. Replace the example path with the full path to your folder:

``` sh
.venv/bin/python tests/data360_reference.py "/path/to/reference-folder/reference.csv"
```

On Windows, run the reference command in PowerShell:

``` powershell
.\.venv\Scripts\python.exe tests/data360_reference.py "C:/path/to/reference-folder/reference.csv"
```

Use the same full path in Stata:

``` stata
do tests/verify_data360.do "/path/to/reference-folder/reference.csv"
```

Run the Stata check within one hour of making the reference. The reference command writes three files side by side: `reference.csv` (year and population), `reference.table.json` (the complete returned table, every cell as text) and `reference.json`. Keep them together; `reference.json` records the query, the Python environment, the retrieval time, and checksums that identify the exact contents of the other two files. The live check requires access to the Data360 test service. Expect a controlled client error, then a PASS with the number of live rows matched before and after Stata import. Delete the reference folder when you no longer need it. Do not commit it.