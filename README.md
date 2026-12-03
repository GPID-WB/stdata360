# stdata360

`stdata360` is a Stata package in development for downloading data from the World Bank's Data360 platform. Stata calls a separate Python package that handles requests to Data360.

Installation and usage instructions will be added later.

## Verify the Data360 connection

Use Stata with Python integration and Python 3.13 (tested with 3.13.13). From
the project root, create a test environment with `uv` and install the tested
revision of the separate client. You need access to its GitHub repository:

```sh
uv venv --python 3.13 .venv
uv pip install --python .venv/bin/python 'py-xcore @ git+https://github.com/tonyfujs/py-xcore@02d7589659aec550492b39661c94b267f1db6f85'
```

On Windows, run these commands in PowerShell:

```powershell
uv venv --python 3.13 .venv
uv pip install --python .venv\Scripts\python.exe 'py-xcore @ git+https://github.com/tonyfujs/py-xcore@02d7589659aec550492b39661c94b267f1db6f85'
```

In a fresh Stata session, from the project root, select that interpreter
(`.venv/Scripts/python.exe` on Windows) and run the offline checks:

```stata
python set exec .venv/bin/python
do tests/verify_data360_offline.do
```

The offline test uses made-up data. Expect controlled errors followed by a final
PASS. It checks successful transfer, a change too small for Stata to detect
after rounding, a missing year, and missing or wrong series labels. The Python
checks also run offline:

```sh
.venv/bin/python -m unittest discover -s tests -v
```

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
```

For the live check, use the shell to run the reference command with the same
Python. Create a new run folder outside the repository first. Replace the
example path with the full path to your folder:

```sh
.venv/bin/python tests/data360_reference.py "/path/to/run-folder/reference.csv"
```

On Windows, run the reference command in PowerShell:

```powershell
.\.venv\Scripts\python.exe tests/data360_reference.py "C:/path/to/run-folder/reference.csv"
```

Use the same full path in Stata:

```stata
do tests/verify_data360.do "/path/to/run-folder/reference.csv"
```

Run the Stata check within one hour of making the reference. Keep `reference.json`
next to `reference.csv`; it records the query, the Python environment, the
retrieval time, and a checksum that identifies the exact CSV contents. The live
check requires access to the Data360 test service. Expect a controlled client
error, then a PASS with the number of live rows matched before and after Stata
import. Delete the run folder when you no longer need it. Do not commit it.
