{smcl}
{* *! version 0.1.0  03dec2026}{...}
{vieweralsosee "[D] frames intro" "help frames intro"}{...}
{vieweralsosee "[D] destring" "help destring"}{...}
{vieweralsosee "[P] PyStata integration" "help python"}{...}
{vieweralsosee "[R] net" "help net"}{...}
{viewerjumpto "Pilot notice" "stdata360##pilot"}{...}
{viewerjumpto "Syntax" "stdata360##syntax"}{...}
{viewerjumpto "Description" "stdata360##description"}{...}
{viewerjumpto "Options" "stdata360##options"}{...}
{viewerjumpto "Setup" "stdata360##setup"}{...}
{viewerjumpto "Examples" "stdata360##examples"}{...}
{viewerjumpto "Stored results" "stdata360##results"}{...}
{viewerjumpto "Failure codes" "stdata360##failures"}{...}
{viewerjumpto "After a failure" "stdata360##after"}{...}
{viewerjumpto "Pilot limits" "stdata360##limits"}{...}
{viewerjumpto "Tested versions" "stdata360##versions"}{...}
{viewerjumpto "Open decisions" "stdata360##decisions"}{...}
{viewerjumpto "Reporting problems" "stdata360##problems"}{...}
{title:Title}

{phang}
{bf:stdata360} {hline 2} Download World Bank Data360 data into Stata (pilot)


{marker pilot}{...}
{title:Pilot notice}

{pstd}
This is a pilot version for trying out with colleagues. It is not a release.

{phang}
o It uses only the Data360 test service, at
{cmd:https://idpms-qa.worldbank.org/disseminate/sdmx}. A test service is a
version of the service kept for trials. It is not the production service,
which is the one the public uses. You cannot choose another service.

{phang}
o It runs only with py-xcore 0.6.0. py-xcore is a Python library: reusable
Python code, installed in the Python that Stata uses.

{phang}
o Only that library contacts Data360. Stata never does.

{phang}
o {cmd:stdata360} installs nothing and changes no setting. You install Python
and the library yourself. See {help stdata360##setup:Setup}.

{phang}
o One query has been tested: Kenya's total population. See
{help stdata360##examples:Examples}.

{phang}
o You need access to the test service and to the library's GitHub repository.

{pstd}
{bf:What to expect.} This version follows py-xcore, which is still in
development. When the library becomes stable, {cmd:stdata360} will change too:
its commands, options, stored results and the layout of the frame may all
change, and do-files written for this version may need changes. After each
update, read this help file again. What you can rely on now is
{cmd:stdata360 check} and the Kenya example. Other queries may work but have
not been tested. Please tell us what you try and what fails: see
{help stdata360##problems:Reporting problems}.


{marker syntax}{...}
{title:Syntax}

{pstd}
Check the setup

{p 8 17 2}
{cmd:stdata360 check}

{pstd}
Download one table into a new frame

{p 8 17 2}
{cmd:stdata360 get}{cmd:,} {opt agency(string)} {opt dataflow(string)}
{opt key(string)} {opt start(string)} {opt frame(name)}

{synoptset 20}{...}
{synopthdr}
{synoptline}
{synopt:{opt agency(string)}}the agency that owns the dataset{p_end}
{synopt:{opt dataflow(string)}}the dataset, which Data360 calls a
dataflow{p_end}
{synopt:{opt key(string)}}the series key: codes that pick the series{p_end}
{synopt:{opt start(string)}}the first period to download{p_end}
{synopt:{opt frame(name)}}the name of the new frame for the data{p_end}
{synoptline}
{p2colreset}{...}
{pstd}
All five options are required. {cmd:stdata360 get} has no other option.
{cmd:stdata360 check} takes no option.


{marker description}{...}
{title:Description}

{pstd}
Data360 is the World Bank's platform for development data. {cmd:stdata360}
brings one Data360 table into Stata. It does not download anything itself: it
asks the Python library py-xcore to do it.

{pstd}
{cmd:stdata360 check} looks at your setup and reports it: the Stata version,
the Python that Stata uses and its version, and whether py-xcore is installed
and is the tested version. It contacts no service and changes nothing. When
something is missing, it says what was found, what is needed, and the exact
next command for you to type. It then stops with a return code of its own. A
return code is the number Stata shows as {cmd:r(#)} when a command stops with
an error. See {help stdata360##failures:Failure codes}.

{pstd}
{cmd:stdata360 get} asks py-xcore for one table from Data360 and copies it
into a new frame. A frame is a separate table in Stata memory. It sits beside
the data you already have open and does not replace them. See
{help frames intro}.

{pstd}
What {cmd:stdata360 get} does, in order:

{phang}
1. It reads the options. If the frame already exists, it stops here. It never
overwrites a frame, and it stops before anything is downloaded.

{phang}
2. It runs the setup check. If the check fails, it stops with the same
message and code as {cmd:stdata360 check}.

{phang}
3. It passes the four query values to py-xcore, unchanged. The library
downloads the table.

{phang}
4. It copies the table into the new frame. The frame mirrors the library's
table: the same columns, with the same names, in the same order, and the same
rows.

{pstd}
The new frame appears only when the copy is complete. You stay in your
current frame, and your current data are not touched. {cmd:stdata360}
copies the table in memory and writes no file.

{pstd}
Every column arrives as text (a string variable), including the year and the
value. {help stdata360##examples:Examples} shows the one line that turns them
into numbers.


{marker options}{...}
{title:Options for stdata360 get}

{phang}
{opt agency(string)} is the code of the agency that owns the dataset. In the
tested example it is {cmd:WB.DEC}.

{phang}
{opt dataflow(string)} is the code of the dataset. Data360 calls a dataset a
dataflow. In the tested example it is {cmd:DF_WDI_POPULATION}.

{phang}
{opt key(string)} is the series key. It is a list of codes, with a dot
between them, that picks the series you want. In the tested example it is
{cmd:KEN.POP._T._T._T.PS.A}. Its seven codes are, in order: the country
({cmd:KEN}, Kenya), the indicator ({cmd:POP}, population), sex, age and
urbanization (each {cmd:_T}, the total), the unit of measure ({cmd:PS}), and
the frequency ({cmd:A}, yearly). The same codes come back in the first seven
columns of the result.

{phang}
{opt start(string)} is the first period to download. In the tested example it
is the year {cmd:2015}.

{phang}
{opt frame(name)} is the name of the new frame that receives the data. It
must be a valid Stata name that does not start with two underscores
({cmd:__}), and the frame must not exist yet. To see the frames you have, type
{stata "frames dir":frames dir}.

{pstd}
Stata does not check the first four values. It passes them to py-xcore as
text, and runs no Stata macro written inside them. As with any Stata option,
spaces at the start and end of a value, and one pair of double quotes around
it, are removed first. Each value can hold at most 5,000 bytes (see
{help stdata360##failures:Failure codes} for bytes). The
command accepts any values, but only the Kenya example has been tested.


{marker setup}{...}
{title:Setup, before the first use}

{pstd}
You do these steps yourself. {cmd:stdata360} installs nothing and changes no
setting.

{phang}
1. Choose a Python 3.11 to 3.14. Python 3.13 is the tested version. To see
which Python Stata uses now, and whether Python has already started in this
session, type {stata "python query":python query}.

{pmore}
One way to get a suitable Python, and the tested one, uses {cmd:uv}. {cmd:uv}
is a separate tool that installs Python and Python libraries. It is not part
of Stata, and you install it yourself. You type its commands in a terminal:
the command-line window of your computer, not Stata. The first line below
makes a Python 3.13 in a new folder of your choice. On macOS, the second line
is then the path of that Python.

{p 12 12 2}
{cmd:uv venv --python 3.13 "<new folder>"}{p_end}
{p 12 12 2}
{cmd:<new folder>/bin/python}

{pmore}
On Windows the path would be {cmd:<new folder>\Scripts\python.exe}, and the
terminal should be PowerShell. This has not been tried on Windows.

{phang}
2. Install the tested py-xcore into that Python. Type the command below in a
terminal, not in Stata, all on one line. On Windows, use PowerShell: the
Command Prompt does not understand the single quotes. Replace {cmd:<path to python>} with
the full path of the Python from step 1. You need access to the library's
GitHub repository.

{p 12 12 2}
{cmd:uv pip install --python "<path to python>" 'py-xcore @ git+https://github.com/tonyfujs/py-xcore@02d7589659aec550492b39661c94b267f1db6f85'}

{pmore}
The long code at the end is a commit: one exact saved version of the
library's code. It is the commit this pilot was tested with.

{phang}
3. Start a new Stata session and point Stata to that Python. Type the line
below with the full path of the Python from step 1. Add {cmd:, permanently}
at the end if Stata should remember it. Otherwise, type the line again in
each new session.

{p 12 12 2}
{cmd:python set exec "<path to python>"}

{phang}
4. Type {stata "stdata360 check":stdata360 check}. When the report ends with
"The setup is ready", you can download.

{pstd}
If Stata already uses a suitable Python that has py-xcore 0.6.0, go straight
to step 4.

{pstd}
When Stata must be restarted:

{phang}
o After you choose another Python, if Python has already started in the
session. Stata cannot switch Python once Python has started. It answers that
Python has been initialized. Restart Stata, then type {cmd:python set exec}
again.

{phang}
o After you install or change py-xcore.

{phang}
o After you install {cmd:stdata360} again with
{cmd:net install stdata360, replace from("<folder or web address>")}. Python
keeps the file it loaded until Stata closes.


{marker examples}{...}
{title:Examples}

{pstd}Check the setup{p_end}
{phang2}{stata "stdata360 check":. stdata360 check}{p_end}

{pstd}
Download Kenya's total population, yearly, from 2015, into a new frame named
{cmd:kenya}. This is the tested example. Type it all on one line.{p_end}
{phang2}{cmd:. stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) frame(kenya)}{p_end}

{pstd}
You stay in your current frame. Look at the first rows of the new
frame{p_end}
{phang2}{cmd:. frame kenya: list TIME_PERIOD OBS_VALUE in 1/5}{p_end}

{pstd}
Every column arrives as text. Turn the year and the value into
numbers{p_end}
{phang2}{cmd:. frame kenya: destring TIME_PERIOD OBS_VALUE, replace}{p_end}

{pstd}
Work inside the new frame. To go back later, type {cmd:frame change} and the
name of your earlier frame ({cmd:default}, unless you changed it){p_end}
{phang2}{cmd:. frame change kenya}{p_end}

{pstd}
Run the example again. The frame must not exist, so drop it first, from
another frame{p_end}
{phang2}{cmd:. frame drop kenya}{p_end}

{pstd}
On 3 December 2026 the test service returned 36 rows and 12 columns for this
example: {cmd:REF_AREA}, {cmd:INDICATOR}, {cmd:SEX}, {cmd:AGE},
{cmd:URBANIZATION}, {cmd:UNIT_MEASURE}, {cmd:FREQ}, {cmd:TIME_PERIOD},
{cmd:OBS_VALUE}, {cmd:UNIT_MULT}, {cmd:OBS_STATUS} and {cmd:DECIMALS}. The
data can change, so do not count on these numbers.


{marker results}{...}
{title:Stored results}

{pstd}
{cmd:stdata360 check} stores the following in {cmd:r()} when the check
passes. All are text.

{synoptset 22}{...}
{synopt:{cmd:r(version)}}version of {cmd:stdata360}{p_end}
{synopt:{cmd:r(stata_version)}}version of Stata{p_end}
{synopt:{cmd:r(python_version)}}version of the Python that Stata uses{p_end}
{synopt:{cmd:r(python_exec)}}full path of that Python{p_end}
{synopt:{cmd:r(pyxcore_version)}}installed version of py-xcore{p_end}
{synopt:{cmd:r(pyxcore_commit)}}commit that the installed py-xcore records;
empty when it records none{p_end}
{synopt:{cmd:r(endpoint)}}address of the Data360 test service; the check
does not contact it{p_end}
{synopt:{cmd:r(warning)}}{cmd:commit_unknown} or {cmd:commit_differs} when
the installed py-xcore 0.6.0 is not known to come from the tested commit;
empty otherwise{p_end}
{synopt:{cmd:r(note)}}{cmd:python_untested} when Python is in the supported
range but is not 3.13; empty otherwise{p_end}
{p2colreset}{...}

{pstd}
{cmd:stdata360 get} stores the following in {cmd:r()} when the download
succeeds:

{synoptset 22}{...}
{synopt:{cmd:r(frame)}}name of the new frame{p_end}
{synopt:{cmd:r(N)}}number of rows (observations) in the frame{p_end}
{synopt:{cmd:r(k)}}number of columns (variables) in the frame{p_end}
{synopt:{cmd:r(agency)}}the agency, as passed to py-xcore{p_end}
{synopt:{cmd:r(dataflow)}}the dataflow, as passed to py-xcore{p_end}
{synopt:{cmd:r(key)}}the series key, as passed to py-xcore{p_end}
{synopt:{cmd:r(start)}}the first period, as passed to py-xcore{p_end}
{synopt:{cmd:r(endpoint)}}address of the service that was used{p_end}
{synopt:{cmd:r(pyxcore_version)}}installed version of py-xcore{p_end}
{synopt:{cmd:r(python_version)}}version of the Python that Stata uses{p_end}
{synopt:{cmd:r(version)}}version of {cmd:stdata360}{p_end}
{p2colreset}{...}


{marker failures}{...}
{title:Failure codes}

{pstd}
Each planned failure has its own return code and its own identifier (a short
fixed name). Stata shows the code as {cmd:r(#)} after the message. In a
do-file, you can read it in {cmd:_rc} after {helpb capture}.

{synoptset 6}{...}
{synopthdr:Code}
{synoptline}
{synopt:{cmd:198}}{cmd:syntax}. The subcommand is missing or is not
{cmd:check} or {cmd:get}, an option is missing or not valid, a word comes
before the comma, a value is longer than 5,000 bytes, or the frame name
is not a valid Stata name or starts with two underscores. This is Stata's
standard code.{p_end}
{synopt:{cmd:110}}{cmd:frame_exists}. The frame named in {opt frame()}
already exists. Nothing is downloaded. Choose another name, or drop the frame
first. This is Stata's standard code.{p_end}
{synopt:{cmd:8361}}{cmd:python_unavailable}. Stata finds no Python on this
computer.{p_end}
{synopt:{cmd:8362}}{cmd:python_unsupported}. The Python that Stata uses is
outside the range 3.11 to 3.14.{p_end}
{synopt:{cmd:8363}}{cmd:handoff_unavailable}. The package's own Python file,
{cmd:stdata360_handoff.py}, cannot be loaded, or it comes from another
version of the package than the command. Install the package again with
{cmd:net install stdata360, replace from("<folder or web address>")}, from
the place you installed it from, and restart Stata.{p_end}
{synopt:{cmd:8364}}{cmd:pyxcore_missing}. py-xcore is not installed in the
Python that Stata uses.{p_end}
{synopt:{cmd:8365}}{cmd:pyxcore_untested}. py-xcore is installed, but it is
not version 0.6.0.{p_end}
{synopt:{cmd:8366}}{cmd:download_failed}. The library reported an error
while it connected to the service or asked for the data. Its own error type
and message are shown.{p_end}
{synopt:{cmd:8367}}{cmd:transfer_failed}. The table could not be copied
exactly: a column that is not text, a missing cell, a text longer than 2045
bytes, a text that holds a NUL character (an invisible character with code
0), a column name that is not a valid Stata name, is a name Stata reserves
(such as {cmd:_all} or {cmd:str5}), or is repeated, row labels that are not
plain row numbers, or a copy that failed or came out incomplete. A byte is a unit of computer storage: a plain letter or
digit takes one byte, a letter with an accent takes two or more.{p_end}
{synopt:{cmd:7102}}Not a planned failure. This is Stata's own code for an
unexpected Python error. It is a defect. Please
{help stdata360##problems:report it}.{p_end}
{synoptline}
{p2colreset}{...}

{pstd}
For codes 8361 to 8365, the message says what was found, what is needed, and
the exact next command for you to type. See {help stdata360##setup:Setup}.


{marker after}{...}
{title:What a failure leaves behind}

{pstd}
Nothing. After any failure there is no new frame and no partly filled frame.
Your current data, your current frame, your other frames and your settings
are as they were before the command. This also holds for code 7102. You can
correct the problem and run the command again.


{marker limits}{...}
{title:Pilot limits}

{phang}
o Text columns only. Every column arrives as text. A table that holds
anything else is refused with code 8367 (see
{help stdata360##failures:Failure codes}). Nothing is renamed or converted.

{phang}
o One tested query: the Kenya example. Other values are passed to the library
as text, but have not been tested.

{phang}
o No list. There is no {cmd:stdata360 list} yet, so you cannot browse or
search datasets from Stata.

{phang}
o No metadata. Information about the dataset, such as its source and units,
is not transferred. Variables get no labels.

{phang}
o No other option. There is no end period, no {cmd:replace}, and no choice of
service.

{phang}
o The test service only, and py-xcore 0.6.0 only.


{marker versions}{...}
{title:Tested and not verified versions}

{pstd}
Tested. The pilot has run with exactly this combination:

{synoptset 12}{...}
{synopt:Stata}StataNow 19.5 MP (build of 3 June 2026) on macOS, Apple
Silicon{p_end}
{synopt:Python}Python 3.13.13, in a {cmd:uv} environment{p_end}
{synopt:Library}py-xcore 0.6.0, at commit
{cmd:02d7589659aec550492b39661c94b267f1db6f85}, installed from
{cmd:github.com/tonyfujs/py-xcore}{p_end}
{synopt:With}pysdmx 1.23.0, pandas 3.1.2, pyarrow 25.0.1, numpy 2.5.5 and
httpx 0.29.0, the libraries py-xcore uses. Other versions may return the
table differently.{p_end}
{synopt:Service}the Data360 test service{p_end}
{p2colreset}{...}

{pstd}
Not verified. None of the following has been run:

{phang}
o Stata 16, 17, 18, and Stata 19 without the StataNow updates. Stata 16 is
the stated minimum, because frames and Python support start there.

{phang}
o Stata editions other than MP.

{phang}
o Windows and Linux.

{phang}
o Python 3.11, 3.12 and 3.14. They are inside the range the library
declares, but they have not been run.

{phang}
o Python from Anaconda or from the operating system.

{phang}
o The production service.

{phang}
o Other datasets and other frequencies.

{phang}
o Pressing Break during a download. Break is the key or button that stops a
running command.

{phang}
o Opening this help page in the Stata window with {cmd:help stdata360}. It has
been checked only after converting it to plain text.


{marker decisions}{...}
{title:Open decisions}

{pstd}
Three decisions are still open with the project team. The pilot does not
take them. For each one it uses a placeholder: a stand-in value that a later
version may change.

{phang}
1. Which Python release of the library users will install. Placeholder: the
tested commit of py-xcore 0.6.0, installed from
{cmd:github.com/tonyfujs/py-xcore}. The library's own description names
{cmd:WB-DECIS/py-xcore} as its home. Which of the two is the release source
is part of this decision.

{phang}
2. The settings of the production service. Placeholder: the address of the
test service only, with no option to change it.

{phang}
3. How errors from the library are shown. Placeholder: Stata shows the
library's own error type and message under one code, 8366
({cmd:download_failed}), and does not translate them.


{marker problems}{...}
{title:Reporting problems}

{pstd}
Report a problem as an issue in the GitHub repository
{browse "https://github.com/GPID-WB/stdata360/issues":GPID-WB/stdata360}.
Include the command you typed, the full message with its return code, and
the report from {cmd:stdata360 check}. Do not include passwords or access
tokens.


{title:Also see}

{psee}
Help: {help frames intro}, {helpb destring}, {helpb python}, {helpb net}
{p_end}

