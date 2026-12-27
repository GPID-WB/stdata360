# stdata360

`stdata360` finds and downloads data from the World Bank's Data360 platform.

## Find and download Kenya's population

Start with `stdata360 choose`. It shows what still has data after each choice. If this is your first use, see [Install](#install) and [Setup](#setup).

1. List the datasets from the agency `WB.DEC`.

   ```stata
   stdata360 datasets, agency(WB.DEC)
   ```

2. In Stata's Results window, click `DF_WDI_POPULATION` to open `choose` for the population dataset.
3. Click `K`, then `KEN` (Kenya) and `POP` (Population). Click `_T` for sex, age and urbanization.
4. Persons and Annual are marked **only option**. Each is the one code with data for that column after the other choices. `choose` adds it to the download command. Click **Download** beside the count. The data go into a new frame, a separate table in Stata memory.
5. Stata names the new frame, such as `data360_1`. Your open data stay as they are. Type `frame change data360_1` to work with the new table, and `frame change default` to go back.

Each link carries all the choices it needs, so an older link still works. Only **Download** downloads data. The link is offered for 1 to 200,000 rows. For more rows or a command too long for a link, use the printed download command. The count is what Data360 reported when the screen opened. If Stata says that Data360 did not report the number of rows, or does not say which codes hold data, the selection may still have data.

### Use the dialog box

Type `db stdata360` in Stata, or click its link in `help stdata360`. Click **List datasets** and pick a dataset. Select the codes, one column at a time. **Choose** sets the code, **Add** adds one and **Keep all** keeps the whole column.

If you edit the years, the first press of **Download** or **Copy** updates the count. Check it and press again. **Download** prints the command in Results. **Copy** gives you the command even above 200,000 rows. A year counts only if the full year lies inside the dates requested.

### Look up the full list

Use `stdata360 describe` to look up columns or the full official list of codes, including for a do-file, a file of Stata commands. See [Look up and search lists](#look-up-and-search-lists).

Links and the dialog work in Stata's own windows. The Stata extensions in Positron and VS Code show plain text. There, or in Stata without windows, open the dataset by typing `stdata360 choose, agency(WB.DEC) dataflow(DF_WDI_POPULATION)`. Then use the command printed at the bottom of each `choose` screen. Replace `<code>` with the code you want. Use `///` to continue a line in a do-file or editor. In Stata's Command window, type the whole command on one line without `///`.

## What this pilot is

This is pilot version 0.7.0, for colleagues to try. It is not a release.

`py-xcore` is the Python library, or reusable code, that makes all requests to Data360. The pilot uses `py-xcore` 0.9.0 and needs access to the Data360 test service, `https://idpms-qa.worldbank.org/disseminate/sdmx`. This is the version kept for trials. `stdata360 setup` installs into its own folder, `~/.local/share/stdata360`. It leaves your permanent Python and Terminal settings alone.

**What to expect.** This version follows `py-xcore`, which is still in development. The commands, options, stored results and the layout of the frame may change. After each update, read `help stdata360` again. Start with `stdata360 check` and the Kenya example. Please tell us what you try and what fails. See [If something fails](#if-something-fails).

## Install

In Stata, install from a local copy of this repository (the project folder). Use the full path of the folder:

``` stata
net install stdata360, from("/full/path/to/stdata360")
```

Or install from GitHub:

``` stata
net install stdata360, from("https://raw.githubusercontent.com/GPID-WB/stdata360/main")
```

`net install` copies four files into Stata's folder for added commands: the command, the help file, the separate Python program and the dialog box. The setup script travels inside the command. To install a newer version over an older one, add `replace` to the same command. You can continue in the same Stata session. Do not run the package with Stata's working folder set to the repository: Stata would then use the files there instead of the installed ones.

To remove the package:

``` stata
ado uninstall stdata360
```

Type `help stdata360` for the full command reference.

### Updating the package

Install again from the same place with `replace`. On a Mac, type `stdata360 setup` once after the update. It saves files that Python would otherwise prepare each time. Each Python-based command started about 0.7 seconds faster on the Mac used for the measurement. Preparing those files needs 128 MB free and uses about 70 MB more on disk. Setup downloads nothing for a complete private Python. If the files cannot be prepared, commands work as before. Then type `stdata360 check`.

### Updating from 0.4.0

Install the package again with `replace`, then type `stdata360 check` in the same session. If the check passes, you can use the Python already set up.

In the Kenya example, `OBS_VALUE` and yearly `TIME_PERIOD` now hold numbers. The old line `keep if TIME_PERIOD == "2020"` stops with a type error because it compares a number to text. Use `keep if TIME_PERIOD == 2020` and remove any `destring` step used to convert those columns.

`start()` and `frame()` are now optional. `filters()` and `end()` are new. The download now stores `r(filters)`, `r(end)` and `r(text_measures)`.

If you set up Python by hand: the separate program ignores two settings that add folders where Python looks for libraries: `PYTHONPATH` and Stata's `python set userpath`. Install `py-xcore` in the Python itself, or use `stdata360 setup`.

## Setup

On a Mac, type in Stata:

``` stata
stdata360 setup
```

Then type in the same session:

``` stata
stdata360 check
```

When the report of `stdata360 check` ends with "The setup is ready", you can look up and download data. You never need to type `python set exec`.

What `stdata360 setup` does:

- It makes a private Python 3.13 with `py-xcore` 0.9.0 in `~/.local/share/stdata360` (`~` is your home folder). It uses `uv`, a separate tool that installs Python and Python libraries. If your computer has no `uv` it can use, setup installs one into that folder with `uv`'s official installer, without changing your Terminal settings.
- It installs `py-xcore` from its release zip. It gets the exact library versions from the release's list, `constraints.txt`.
- It contacts only `uv`'s installer site, `uv`'s Python downloads, PyPI (for the libraries `py-xcore` needs) and GitHub (for `py-xcore` and the list). It never contacts Data360 and never starts Python in your Stata session.
- Python and its libraries take about 270 MB on disk. Files for faster starts take about 70 MB more. The first time it downloads about 100 to 200 MB and can take a few minutes; Stata waits until it is done.
- It shows a short summary in Stata and adds a full log to `~/.local/share/stdata360/setup.log`.
- It builds a Python for the chip type Stata runs on (Apple Silicon or Intel).
- Run again, setup prepares the files for faster starts if they are needed. It says "already set up" when they are ready. Setup rebuilds Python if the installation is incomplete or uses different versions from the ones required.
- Only one setup runs at a time in the folder. If Stata closed in the middle of a setup, setup may say another setup is running: delete `~/.local/share/stdata360/setup.lock` and type `stdata360 setup` again.
- To use another folder, set the environment setting `STDATA360_HOME` to its full path (one that starts with `/`) before you start Stata. Use a folder for stdata360 only: setup deletes nothing it did not make, and stops if that folder holds a `python` or `cache` folder of yours.
- To undo it, delete the folder `~/.local/share/stdata360`.

`stdata360 check`, `datasets`, `choose`, `describe` and `get` use the private Python when setup has completed it. Otherwise they use the Python that Stata is set to. They run it as a separate program and leave Stata's own Python alone. They work even when Python is already running inside Stata, including in the Stata MCP, the Stata connection of VS Code and Positron.

If Stata is already running the private Python itself, `stdata360 setup` stops with code 8370 to avoid rebuilding a Python in use. Restart Stata, then type `stdata360 setup`.

If setup cannot install `uv`, it shows one line to type in Terminal, `curl -LsSf https://astral.sh/uv/install.sh | sh`, and asks you to type `stdata360 setup` again. This line is `uv`'s standard installer: it puts `uv` in its usual place and may add a line to your Terminal startup file. Setup itself does not.

### If setup is not available (Windows) or fails

Set up Python by hand, once:

1. Get a Python 3.11 to 3.14. Python 3.13 is the tested version. One way uses `uv`. Type its commands in a terminal, not in Stata:

   ``` sh
   uv venv --python 3.13 "/full/path/to/new-folder"
   ```

   The Python is then `/full/path/to/new-folder/bin/python` (on Windows, `\Scripts\python.exe` instead of `/bin/python`).

2. Install the tested `py-xcore` into that Python, in the terminal. On Windows, use PowerShell: the Command Prompt does not understand the single quotes.

   ``` sh
   uv pip install --python "/full/path/to/new-folder/bin/python" 'py-xcore @ https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip' -c https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt
   ```

   The first address is the zip file of `py-xcore`'s release 0.9.0 on GitHub. The address after `-c` gives `uv` the list of tested library versions. The separate program ignores two settings that add folders where Python looks for libraries: `PYTHONPATH` and Stata's `python set userpath`. Install `py-xcore` in the Python itself, or use `stdata360 setup`.

3. Point Stata to that Python and check the setup:

   ``` stata
   python set exec "/full/path/to/new-folder/bin/python"
   stdata360 check
   ```

   Add `, permanently` to the first line if Stata should remember the choice. Otherwise, type that line again in each new session. If Python has already started and you need to change the one Stata is set to, restart Stata before typing `python set exec`. When the report ends with "The setup is ready", you can download. If something is missing, `stdata360 check` says what it found, what is needed, and the exact command to type next. On a Mac, a complete private Python from `stdata360 setup` takes precedence; delete its folder to use your own Python.

The Windows commands and paths in this file have not been run on Windows.

## Usage

### Choose by command

```text
stdata360 choose, agency(string) dataflow(string) [filters(string) start(string) end(string) column(string) keep(string) add letter(string) search(string)]
```

Give the agency and the dataset code in `agency()` and `dataflow()`. A dataflow is Data360's name for a dataset. `filters()` sets the codes already chosen. `start()` and `end()` set the dates.

- `column()` opens the codes that have data with your other choices. Use a column with an official code list that identifies a series, such as `REF_AREA`. By default, `choose` opens the first column still open.
- `keep()` lists columns to keep in full, separated by spaces.
- `add` adds the next code to those already chosen for that column.
- `letter()` shows names beginning with one letter from A to Z. Use `letter(other)` for the rest.
- `search()` shows codes or names containing the text. It ignores capitals and accents. Use it or `letter()`, one at a time.

`add`, `letter()` and `search()` need `column()`. `add` needs that column in `filters()`. Use each column once, in `keep()` or `filters()`. Use the same kind of columns in `keep()` as in `column()`.

In `choose` and `get`, the short forms are `a` for `agency()`, `d` for `dataflow()`, `f` for `filters()`, `st` for `start()` and `e` for `end()`, plus `c`, `k` and `l` for `column()`, `keep()` and `letter()` in `choose` and `k` for `key()` in `get`.

`choose` creates no frame. After it runs, `r(N)` holds the count, missing (`.`) if Data360 did not say. `r(filters)` holds the chosen filters. `r(command)` holds the download command, if available. It also stores `r(agency)`, `r(dataflow)`, `r(endpoint)` (the service address), `r(version)` (the package version), `r(pyxcore_version)` and `r(python_version)`. A missing count or zero rows can be a successful result. See [If something fails](#if-something-fails) for return codes.

### Keep the command for a do-file

The full command for Kenya's total population from 2015 through 2020 is below. `filters()` picks series by column name and code.

```stata
stdata360 get, ///
    agency(WB.DEC) ///
    dataflow(DF_WDI_POPULATION) ///
    filters( ///
        REF_AREA=KEN ///
        INDICATOR=POP ///
        SEX=_T ///
        AGE=_T ///
        URBANIZATION=_T ///
        UNIT_MEASURE=PS ///
        FREQ=A ///
    ) ///
    start(2015) end(2020)
```

Use all seven names to pick one series. If you leave out a name, all available categories for that name come back. Write each name once, followed by `=` and one or more codes. Spaces or commas can separate the words. Match the dataset's names and codes exactly, including capital letters. Use plain codes without quotes or operators such as `ne:`. A wrong name in `filters()` brings up the available names. Look for `filters(): yes` in `describe`. A column needs an official list of codes, whatever its role. Use `start()` and `end()` for `TIME_PERIOD`. For a column without a code list, download first and then use `keep if`.

The command picks the first free frame name from `data360_1`, `data360_2`, and so on. It shows the name and stores it in `r(frame)`. You stay in your current frame. The new frame has no file name and is marked as unsaved.

Choose the same data by key, a list of series codes joined by dots. This time, name the new frame `kenya`.

``` stata
stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) ///
    key(KEN.POP._T._T._T.PS.A) start(2015) end(2020) frame(kenya)
```

To look at the result, type `frame kenya: list TIME_PERIOD OBS_VALUE in 1/5`, or move to the new frame with `frame change kenya`.

Use `key(*)` to ask for a whole dataset. Try it with milled rice. A whole dataset can be large and need a lot of memory.

``` stata
stdata360 get, agency(TN1) dataflow(MILLED_RICE) key(*)
```

Always give `agency()` and `dataflow()` and exactly one of `filters()` and `key()`. With both, Data360 would ignore the filters. `start()` and `end()` are optional and include the periods given. A year counts only when it fits entirely inside the dates requested. `frame()` is optional. If you give a frame name, use a valid, unused Stata name that does not start with two underscores. To reuse a name, drop its frame from another frame with a command such as `frame drop kenya`.

### Look up and search lists

```text
stdata360 datasets [, agency(string) frame(string)]
stdata360 describe, agency(string) dataflow(string) [column(string) all frame(string)]
```

`datasets` asks for all agencies if `agency()` is omitted or set to `*`. On 25 December 2026, `WB.DEC`, `WB.DEC.IG` and `TN1` could be listed. The full list and the list for `WB.DEC.DG` could not be read. An incomplete entry can stop py-xcore from reading a list (py-xcore issue 60). You can still describe a known dataset in that agency, such as `DF_PIP`.

A dataset link opens `choose` for its latest version. `describe` shows dimensions (columns that identify a series or period), then measures (the values), then attributes (details about the values). Dimensions appear in the order used in `key()`. With `column()`, the command shows codes that Data360 reports as having at least one row. The row can have a missing value. Codes that have data one by one may have none together.

Use `all` with `column()` to include the full official list. When Data360 can tell, the codes are marked `(has data)` or `(no data)`. If availability is not known, the official list is shown and the dataset may still have data. A confirmed count of zero means no data. Data360 does not report availability for attributes or measures. Data360 may report data for a code outside the official list. Stata shows that code with a blank name and a warning because `filters()` refuses it.

Both commands show their results in Stata. Add `frame(name)` to save a copy in a new frame. With no name, the list is shown without creating a frame. At most 300 codes are shown, and the frame keeps the full list. For example, save the official indicator list for the Poverty and Inequality Platform and find names that contain "poverty".

```stata
stdata360 describe, agency(WB.DEC.DG) dataflow(DF_PIP) column(INDICATOR) all frame(codes)
frame codes: list if strpos(lower(name), "poverty")
```

| Listing | Columns in the new frame |
|---|---|
| `datasets` | `agency`, `dataflow`, `version`, `name`, sorted by agency, dataset code and version |
| `describe` | `column`, `name`, `role`, `in_filters`, `codes`, `codes_with_data`. The role is `dimension`, `measure` or `attribute`. |
| `describe` with `column()` | `code`, `name`, `has_data`, sorted by code |

`in_filters` is 1 if the column can be used in `filters()`, and 0 otherwise. `codes` is the size of the official list and is missing for a column without a list. `codes_with_data` is the number of codes with data. `has_data` is 1 for a code with data and 0 for a code with none. Both `codes_with_data` and `has_data` are missing (`.`) when Data360 does not say. Codes stay text and names are blank if Data360 gives none.

After either listing, `r(N)` counts all rows, including codes beyond the screen limit. `r(frame)` is empty unless a frame was saved. Both commands also store `r(agency)` (empty for all agencies), `r(endpoint)` (service address), `r(version)` (package version), `r(pyxcore_version)` and `r(python_version)`. After `describe`, `r(dataflow)` holds the dataset code and `r(column)` holds the requested column name, if any.

### Values in the new frame

The command keeps the numbers that `py-xcore` delivers. A measure is a column of values such as `OBS_VALUE`. A text measure with no list of codes becomes a number column if it has at least one nonblank entry and every nonblank entry is a number Stata can store. If an entry such as `<0.1` prevents the conversion, the whole measure stays text. The command shows the column and the first entry that it could not convert. Codes such as `01` stay text, with their leading zeros.

A `TIME_PERIOD` column with four-digit years and optional blanks holds numbers. Periods written as quarters or months stay text. Blank cells become `.` in number columns and `""` in text columns.

When Data360 defines a column as `Float`, `py-xcore` delivers about seven digits of precision. Stata usually stores these numbers in a `float`. It uses a `double`, which holds about 16 digits, if the column has a number too large or too close to zero for a `float` to keep. It keeps the numbers `py-xcore` delivered, with the precision they already had.

After a download, `r(filters)` holds the filter text, `r(end)` holds the last period requested, and `r(text_measures)` lists the measures that stayed text because an entry could not be converted. See `help stdata360` for the full list.

## If something fails

Each planned failure shows a message and stops with its own return code, the number Stata shows as `r(#)`. After a failed `check`, listing or download, there is no new frame and your data, frames and settings are as before. A failed `stdata360 setup` can leave a partly built folder `~/.local/share/stdata360` and its `setup.log`. The commands skip a partly built Python. Type `stdata360 setup` again to rebuild it, or delete the folder.

| Code | Name | Meaning |
|------|------|---------|
| 198 | `syntax` | A subcommand or option is missing or invalid. `describe` needs `agency()` and `dataflow()`. Use `all` only with `column()`. Empty values and values containing only spaces count as omitted for a listing. `choose` needs `agency()` and `dataflow()` and checks which options can go together. For `get`, give exactly one of `key()` and `filters()`. Query values must be valid UTF-8 (the way Stata reads text) and at most 5,000 bytes. A plain letter takes one byte and a letter with an accent takes two or more. Give `frame()` a valid Stata name without two underscores at the start. |
| 110 | `frame_exists` | The frame already exists. Nothing is downloaded. |
| 8361 | `python_unavailable` | Stata finds no Python. |
| 8362 | `python_unsupported` | The Python that Stata is set to is outside 3.11 to 3.14. |
| 8363 | `handoff_unavailable` | The package's own Python file is missing, unreadable or from another version. Install again with `replace`, then type `stdata360 check`. |
| 8364 | `pyxcore_missing` | The selected Python could not load `py-xcore`. |
| 8365 | `pyxcore_untested` | `py-xcore` is installed but is not version 0.9.0. |
| 8366 | `download_failed` | The service call failed or returned an answer the program could not use. If the full list cannot be read, try one agency. If an agency's list cannot be read, try describing a known dataset. For a connection failure, check your internet connection and try again later. |
| 8367 | `transfer_failed` | Stata has no room for another frame or the table could not be copied exactly. The message may report an unsupported kind of column, a number Stata cannot store safely, a coded column delivered as numbers, missing column definitions, invalid text, or a copy that failed. The command needs plain row numbers and between 1 and 32,767 columns with distinct, valid names. A text cell can hold up to 2,045 bytes and cannot include NUL, the invisible character with code 0. |
| 8368 | `setup_unavailable` | `stdata360 setup` runs on a Mac only, for now. The message shows the steps by hand. |
| 8369 | `setup_failed` | `stdata360 setup` could not finish: `uv` could not be installed (the message shows the line to type in Terminal), an install step failed (the message names it), the folder name holds a character setup cannot use or is not a full path, another setup is running in the same folder, the folder holds a `python` or `cache` folder that setup did not make, or Stata cannot find your home folder or write a temporary file. Details are in `setup.log`. |
| 8370 | `python_other_started` | `setup` only. Stata is using the private Python that setup would rebuild. Restart Stata, then type `stdata360 setup`. |
| 8371 | `request_refused` | An agency can be unknown or have no datasets. `describe` refuses an unknown column or a column without a list of codes. `choose` refuses a column repeated in `keep()` or included in both `keep()` and `filters()`. It also refuses invalid names or codes, and names, codes or dates that cannot be used in links. For `get`, check the agency, dataset, key, filter names and codes, or periods in `start()` and `end()`. Match codes exactly, including capital letters. |
| 8372 | `no_data` | The list of datasets or list of codes is empty, or a download request has no rows. For a download, try other periods or selections. |
| 8373 | `program_failed` | The separate Python program did not return a usable result. The message shows the last lines the program wrote, if available. |

For codes 8361 to 8365 and 8368 to 8370, the message gives the exact command to type next. On a Mac, the first suggestion for codes 8361, 8362, 8364 and 8365 is `stdata360 setup`. Report problems as an issue in [GPID-WB/stdata360](https://github.com/GPID-WB/stdata360/issues). Include the command, the full message, and the report from `stdata360 check`. Do not include passwords or access tokens.

If you press Break, the command stops with Stata's usual code 1.

## Pilot limits

- Column names use plain letters, digits and underscores (`_`) only, up to 32 characters. The first character must be a plain letter or underscore. Stata's reserved names, such as `_all`, are also refused.
- Each download uses a fresh frame. The pilot runs on the test service.
- No metadata in the data that `get` downloads: the source, units and variable labels are not transferred. `describe` shows the names of columns and codes.
- `stdata360 setup` on a Mac only, and no option to remove the private Python (delete its folder).

## Tested and not verified versions

Tested together: StataNow 19.5 MP (build of 3 June 2026) on macOS, Apple Silicon; Python 3.13.13 in a `uv` environment, and Python 3.13.14 installed by `stdata360 setup` with `uv` 0.12.0; `py-xcore` 0.9.0 from its release zip `https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip` (commit `0c43e68`); and the Data360 test service. The release's `constraints.txt` gives the full list of tested libraries, including pysdmx 1.23.0, pandas 3.0.5, pyarrow 24.0.0, numpy 2.2.6 and httpx 0.28.1. Other versions of these libraries may return the table differently and have not been tested.

Not verified:

- Stata 16, 17, 18, and Stata 19 without the StataNow updates. Stata 16 is the stated minimum.
- Stata editions other than MP.
- Windows and Linux. The Windows line that starts the separate Python program has been written and has yet to be run.
- Python 3.11, 3.12 and 3.14. They are inside the supported range, but `stdata360` has not run with them.
- `stdata360 setup` on an Intel Mac, and behind a proxy or a company network.
- Python from Anaconda or from the operating system.
- The production service, and downloads at frequencies other than yearly.
- Downloads with `get` from datasets other than the two tested ones: Kenya's population (`WB.DEC`, `DF_WDI_POPULATION`) and milled rice (`TN1`, `MILLED_RICE`). For the listings, the codes with data were compared with complete downloads of milled rice and of `DF_WDI_LABOR`.
- Pressing Break in the Stata window during a download. The terminal test uses Ctrl-C.
- Opening `help stdata360` in the Stata window.

## Open decisions

Two decisions are still open with the project team. For each one the pilot uses a placeholder, a stand-in value that a later version may change:

1. The installable Python release. Partly settled: `py-xcore` now has public release tags, and `stdata360 setup` installs the zip of release 0.9.0 from `tonyfujs/py-xcore`. The library is not on PyPI. The library's own description names `WB-DECIS/py-xcore` as its home; which of the two is the release source is still open.
2. The production service settings. Placeholder: the test service address only, with no option to change it.

**Settled.** Stata uses separate codes for a refused request (8371), a valid request with no data (8372), and a service failure (8366). For errors from `py-xcore`, the message says what happened and includes the library's own text. If the separate program leaves no usable result, Stata gives code 8373.

## Run the pilot checks

This is for people who work on the package. The test runner `tests/run_pilot_checks.py` starts fresh Stata sessions, usually in batch mode (Stata run from the terminal, with no windows). The `hosted` case starts Stata inside another Python, as the Stata MCP does. Each pilot session starts outside the repository, installs the package into a throwaway folder, and changes no permanent Stata or Python setting. Each session also gets `STDATA360_HOME`, a folder inside the run folder, as stdata360's folder: your own private Python in `~/.local/share/stdata360` never affects a check and is never changed. Where a case needs a complete private Python without downloads, the runner uses a stand-in linked to the tested Python's environment, and the setup cases use copies. It checks after each case that this environment is intact. The `regression` case reruns earlier checks from the repository root and writes its log in the run folder. It needs the test environment `.venv` from the next section. From the project root:

``` sh
.venv/bin/python -B tests/run_pilot_checks.py --case all --stata "/Applications/StataNow/StataMP.app/Contents/MacOS/stata-mp" --python .venv/bin/python --bare-python "/path/to/python-without-py-xcore" --unsupported-python "/path/to/python-3.15" --run-dir "/path/to/new-run-folder"
```

- `--case`: one or more of `install`, `check`, `guidance`, `list-offline`, `choose-offline`, `dialog-offline`, `get-offline`, `get-preserve`, `regression`, `setup-offline`, `setup-full-offline`, `setup-compile-offline`, `sessions`, `hosted`, `list-live`, `choose-live`, `get-live`, `setup-live`, `dialog-window`, or `all`. `list-offline` checks the dataset, column and code listings with a stand-in client. `choose-offline` follows the links of `choose` from the first screen to the download. `dialog-offline` checks what fills the lists of the dialog box; `dialog-window` runs the dialog in a Stata window of its own, only when you name it. `get-offline` checks the returned table and failures with empty memory. `get-preserve` repeats the failures with data in memory and checks comparisons with a reference. `setup-offline` runs `stdata360 setup` from an installed copy with a stand-in `uv` (no downloads); `setup-full-offline` does it once with the complete libraries, and `setup-compile-offline` checks setups that cannot prepare the files for faster starts. `sessions` checks which Python is used under different Stata session settings. `list-live`, `choose-live`, `get-live` and `setup-live` need `--live`. `setup-live` uses about 340 MB of disk space in the run folder.
- `--stata`: the Stata program that runs in batch mode. The path above is an example for StataNow MP on macOS.
- `--python`: the tested Python, with `py-xcore` 0.9.0 and its tested libraries. It must be the Python of a virtual environment, such as `.venv/bin/python`.
- `--run-dir`: a new empty folder outside the repository. The runner refuses any other folder. Use a new folder for every run.
- `--source`: the folder or web address to install from. The default is this repository.
- `--bare-python` and `--unsupported-python`: a supported Python without `py-xcore`, and a Python outside 3.11 to 3.14. The cases `guidance`, `list-offline`, `choose-offline` and `dialog-offline` use both, `sessions` the second. The example uses Python 3.15 for it.
- `--old-python` optionally points to Python 3 below 3.11. Without it the runner reports that the lower limit was not tested.
- `--live` and `--reference`: see below.

The runner prints one line per check (`ok` or `NOT ok`) and a last line that starts with `RESULT:`. Trust these lines, not Stata: batch Stata reports success even when a do-file fails. The run folder keeps the logs, `results.json` and `environment.json`, which also records the versions of `py-xcore`, pysdmx, pandas, pyarrow, numpy and httpx in the tested Python. The `-B` stops Python from writing cache files into the repository.

The setup script has two copies. `stdata360_setup.sh` is the reference copy: read it and edit it there. The command `stdata360.ado` holds the copy that users run, in the program `stdata360_setup_script`, because `net install` does not copy `.sh` files. After editing the reference copy, run `.venv/bin/python -B tests/setup_script_copy.py --update` to rewrite the copy in the command; a unit test fails while the two differ. The script must hold no backtick and no double quote followed by an apostrophe, which Stata would read as its own syntax. The unit tests in `tests/test_stdata360_setup.py` run the script with a stand-in `uv`; `STDATA360_SETUP_PATH` replaces the script's list of folders where it looks for `uv`.

When you change the package, raise its version in all four places that hold it: the `*!` line of `stdata360.ado`, `HANDOFF_VERSION` in `stdata360_handoff.py`, the `*!` line of `stdata360.sthlp`, and the description in `stdata360.pkg`. A unit test checks that the four agree. `stdata360 check` compares the version numbers of the command and the separate Python file, so it cannot tell two copies with the same number apart.

The live case `get-live` contacts the test service. It runs only with `--live`, and it needs a fresh reference: make one with the reference command in the next section, adding `--pilot` before the file name so that it saves all four live queries, within the hour before, in its own new folder outside the repository. Do not put it in the run folder, which must be empty when the runner starts. Then pass it with `--reference`:

``` sh
.venv/bin/python -B tests/run_pilot_checks.py --case get-live --live --reference "/path/to/reference-folder/reference.csv" --stata "/Applications/StataNow/StataMP.app/Contents/MacOS/stata-mp" --python .venv/bin/python --run-dir "/path/to/new-run-folder"
```

Delete the run folder when you no longer need it. Do not commit it.

## Verify the Data360 connection

Use Stata with Python integration and Python 3.13 (tested with 3.13.13). From the project root, create a test environment with `uv` and install the tested release of the separate client:

``` sh
uv venv --python 3.13 .venv
uv pip install --python .venv/bin/python 'py-xcore @ https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip' -c https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt
```

On Windows, run these commands in PowerShell:

``` powershell
uv venv --python 3.13 .venv
uv pip install --python .venv\Scripts\python.exe 'py-xcore @ https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip' -c https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt
```

In a fresh Stata session, from the project root, select that interpreter (`.venv/Scripts/python.exe` on Windows) and run the offline checks:

``` stata
python set exec .venv/bin/python
do tests/verify_data360_offline.do
```

The offline test uses made-up data. Expect controlled errors followed by a final PASS. It checks successful transfer, a change too small for Stata to detect after rounding, a missing year, and missing or wrong series labels. The Python checks also run offline:

``` sh
.venv/bin/python -B -m unittest discover -s tests -v
```

``` powershell
.\.venv\Scripts\python.exe -B -m unittest discover -s tests -v
```

For the live check, use the shell to run the reference command with the same Python. Create a new reference folder outside the repository first. Replace the example path with the full path to your folder:

``` sh
.venv/bin/python -B tests/data360_reference.py "/path/to/reference-folder/reference.csv"
```

On Windows, run the reference command in PowerShell:

``` powershell
.\.venv\Scripts\python.exe -B tests/data360_reference.py "C:/path/to/reference-folder/reference.csv"
```

Use the same full path in Stata:

``` stata
do tests/verify_data360.do "/path/to/reference-folder/reference.csv"
```

Run the Stata check within one hour of making the reference. The reference command writes three files side by side. `reference.csv` holds the year and population, `reference.table.json` holds the returned table for comparison, and `reference.json` records the query, the Python environment, the retrieval time, and checksums that identify the exact contents of the other two files. Keep them together. The live check requires access to the Data360 test service. Expect a controlled client error, then a PASS with the number of live rows matched before and after Stata import. Delete the reference folder when you no longer need it. Do not commit it.
