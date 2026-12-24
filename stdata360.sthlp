{smcl}
{* *! version 0.4.0  23dec2026}{...}
{vieweralsosee "[D] frames intro" "help frames intro"}{...}
{vieweralsosee "[D] destring" "help destring"}{...}
{vieweralsosee "[P] PyStata integration" "help python"}{...}
{vieweralsosee "[R] net" "help net"}{...}
{viewerjumpto "Pilot notice" "stdata360##pilot"}{...}
{viewerjumpto "Syntax" "stdata360##syntax"}{...}
{viewerjumpto "Description" "stdata360##description"}{...}
{viewerjumpto "Options" "stdata360##options"}{...}
{viewerjumpto "Setting up Python" "stdata360##setup"}{...}
{viewerjumpto "If setup is not available" "stdata360##manual"}{...}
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
o It runs only with py-xcore 0.9.0. py-xcore is a Python library: reusable
Python code, installed in the Python that Stata uses.

{phang}
o Only that library contacts Data360. Stata never does.

{phang}
o On a Mac, {cmd:stdata360 setup} installs a private Python with py-xcore for
{cmd:stdata360}, in a folder of its own. {cmd:stdata360} installs only into
that folder, and never changes your permanent Python setting. See
{help stdata360##setup:Setting up Python}.

{phang}
o One successful query has been tested: Kenya's total population. See
{help stdata360##examples:Examples}.

{phang}
o You need access to the test service.

{pstd}
{bf:What to expect.} This version follows py-xcore, which is still in
development. When the library becomes stable, {cmd:stdata360} will change too:
its commands, options, stored results and the layout of the frame may all
change, and do-files written for this version may need changes. After each
update, read this help file again. What you can rely on now is
{cmd:stdata360 check} and the Kenya example. Kenya is the only tested
download that returns data. Please tell us what you try and what fails: see
{help stdata360##problems:Reporting problems}.


{marker syntax}{...}
{title:Syntax}

{pstd}
Set up a private Python with py-xcore (Mac)

{p 8 17 2}
{cmd:stdata360 setup}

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
{cmd:stdata360 setup} and {cmd:stdata360 check} take no option.


{marker description}{...}
{title:Description}

{pstd}
Data360 is the World Bank's platform for development data. {cmd:stdata360}
brings one Data360 table into Stata. It does not download anything itself: it
asks the Python library py-xcore to do it.

{pstd}
{cmd:stdata360 setup} prepares, on a Mac, a private Python with the tested
py-xcore, in a folder that {cmd:stdata360} picks. After it has run,
{cmd:stdata360 check} and {cmd:stdata360 get} use that Python by themselves.
You never need to type {cmd:python set exec}. See
{help stdata360##setup:Setting up Python}.

{pstd}
{cmd:stdata360 check} looks at your setup and reports it: the Stata version,
the Python that Stata uses and its version, and whether py-xcore is installed
and is the tested version. It contacts no service. The one thing it may
change is which Python Stata uses in this session: see
{help stdata360##switch:the automatic switch}. When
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
returns the table. If Data360 has no data for a valid request,
{cmd:stdata360 get} stops with code 8372 and creates no frame.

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
Kenya example is the only tested query that returns data.


{marker setup}{...}
{title:Setting up Python}

{pstd}
On a Mac, type

{p 12 12 2}
{stata "stdata360 setup":stdata360 setup}

{pstd}
Then restart Stata and type {cmd:stdata360 check}. When the report ends with
"The setup is ready", you can download. This is the easiest way, and the
first one to try.

{pstd}
{bf:What setup does.} It makes a private Python 3.13 with py-xcore 0.9.0 for
{cmd:stdata360}. It uses {cmd:uv}, a separate tool that installs Python and
Python libraries. If your computer has no {cmd:uv} that it can use, setup
installs one with {cmd:uv}'s official installer, into its own folder, without
changing your Terminal settings. Then it downloads Python 3.13 and installs
py-xcore 0.9.0 from its release zip on GitHub. It uses the release's
{cmd:constraints.txt}, a list of the exact library versions tested with
py-xcore, and checks that py-xcore loads. It contacts only {cmd:uv}'s
installer site, {cmd:uv}'s Python downloads, PyPI (for the libraries py-xcore
needs) and GitHub. It never contacts Data360 and never starts Python in
your Stata session.

{pstd}
{bf:Where.} Everything goes into one folder, {cmd:~/.local/share/stdata360}
({cmd:~} is your home folder): the environment in {cmd:python}, Python itself
in {cmd:pythons}, {cmd:uv} in {cmd:uv} if setup installed it, and a log in
{cmd:setup.log}. Setup keeps its files in this folder. It also uses two
short-lived files in Stata's temporary folder. It writes no shell profile and
no Stata setting.

{pstd}
{bf:Size and time.} About 270 MB on disk. The first time, setup downloads
about 100 to 200 MB and can take a few minutes. Stata shows no progress and
waits until it is done. Setup removes its download cache at the end.

{pstd}
{bf:Running it again.} If the private Python is complete, holds the tested
py-xcore and records the tested {cmd:constraints.txt} address, setup says
"already set up" and changes nothing. Otherwise, for
example after an interrupted run or when a new version of {cmd:stdata360}
needs another py-xcore, it builds the private Python again from the start.
Setup builds a Python for the chip type Stata runs on (Apple Silicon or
Intel), and builds it again if the chip type or the Python version differs.

{pstd}
{bf:One at a time.} Only one setup runs at a time in the folder. If Stata
closed in the middle of a setup, setup may say that another setup is running:
delete {cmd:~/.local/share/stdata360/setup.lock} and type
{cmd:stdata360 setup} again.

{pstd}
{bf:Another folder.} To use another folder, set the environment setting
{cmd:STDATA360_HOME} to its full path (one that starts with /) before you start
Stata. Use a folder for {cmd:stdata360} only: setup deletes nothing it did not
make, and stops if that folder holds a {cmd:python} or {cmd:cache} folder of
yours.

{pstd}
{bf:The log.} Setup shows a short summary in Stata. The full record of each
run is added to {cmd:~/.local/share/stdata360/setup.log}. When setup fails,
its message names the step that failed and the log.

{pstd}
{bf:If uv cannot be installed.} Setup shows one line to type in Terminal,
{cmd:curl -LsSf https://astral.sh/uv/install.sh | sh}, and asks you to type
{cmd:stdata360 setup} again. This line is {cmd:uv}'s standard installer. It
puts {cmd:uv} in its usual place and may add a line to your Terminal startup
file; setup itself does not.

{pstd}
{bf:To undo.} Delete the folder {cmd:~/.local/share/stdata360}, for example
in the Finder (Go > Go to Folder). Nothing else needs undoing.

{marker switch}{...}
{pstd}
{bf:The automatic switch.} When the private Python is complete,
{cmd:stdata360 check} and {cmd:stdata360 get} switch Stata to it by
themselves, before Python starts, for this Stata session only. They show the
line "Using stdata360's private Python for this session". The switch is never
permanent: your own Python setting is unchanged in the next session. A
half-built private Python, left by an interrupted or failed setup, is never
used. If you want to use another Python with {cmd:stdata360}, delete the
folder first.

{pstd}
{bf:When Stata must be restarted.}

{phang}
o Python cannot be switched once it has started in a Stata session. If
Python has already started with another Python, {cmd:stdata360 check} and
{cmd:stdata360 get} stop with code 8370. Restart Stata, then type
{cmd:stdata360 check}.

{phang}
o {cmd:stdata360 setup} always ends by asking you to restart Stata before
{cmd:stdata360 check}, so the steps are the same every time. The restart is
required only if Python had already started when you ran setup; setup still
runs then.

{phang}
o Setup never rebuilds a Python that Stata is using. If Stata already uses the
private Python in this session, setup stops with code 8370 and changes
nothing. Restart Stata, then type {cmd:stdata360 setup}.

{phang}
o After you install {cmd:stdata360} again with
{cmd:net install stdata360, replace from("<folder or web address>")}, restart
Stata. Python keeps the file it loaded until Stata closes.

{marker manual}{...}
{title:If setup is not available or fails}

{pstd}
{cmd:stdata360 setup} works on a Mac only, for now. On Windows it stops with
code 8368. There, or when setup fails, set up Python by hand:

{phang}
1. Choose a Python 3.11 to 3.14. Python 3.13 is the tested version. To see
which Python Stata uses now, and whether Python has already started in this
session, type {stata "python query":python query}.

{pmore}
One way to get a suitable Python, and the tested one, uses {cmd:uv}. You type
its commands in a terminal: the command-line window of your computer, not
Stata. The first line below makes a Python 3.13 in a new folder of your
choice. On macOS, the second line is then the path of that Python.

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
the full path of the Python from step 1.

{p 12 12 2}
{cmd:uv pip install --python "<path to python>" 'py-xcore @ https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip' -c https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt}

{pmore}
The first address is the zip file of py-xcore's release 0.9.0 on GitHub.
The address after {cmd:-c} gives {cmd:uv} the list of tested library versions.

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
If Stata already uses a suitable Python with py-xcore 0.9.0 and its tested
libraries, go straight to step 4. If you choose another Python while Python
has already started in the session, Stata answers that Python has been
initialized: restart Stata, then type {cmd:python set exec} again. Restart
Stata also after you install or change py-xcore. On a Mac, a complete private Python from
{cmd:stdata360 setup} takes precedence: delete its folder to use your own.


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
{synopt:{cmd:r(pyxcore_url)}}address of the zip file the installed py-xcore
came from; empty when it records none{p_end}
{synopt:{cmd:r(pyxcore_commit)}}commit that the installed py-xcore records;
empty when it records none{p_end}
{synopt:{cmd:r(endpoint)}}address of the Data360 test service; the check
does not contact it{p_end}
{synopt:{cmd:r(warning)}}{cmd:source_unknown} when the installed py-xcore
0.9.0 records neither an address nor a commit, {cmd:source_differs} when it
comes from neither the tested zip nor the tested commit; empty otherwise.
(Version 0.1.0 used the names {cmd:commit_unknown} and
{cmd:commit_differs}.){p_end}
{synopt:{cmd:r(note)}}{cmd:python_untested} when Python is in the supported
range but is not 3.13; empty otherwise{p_end}
{synopt:{cmd:r(switched)}}{cmd:1} when this check switched Stata to the
private Python; {cmd:0} otherwise{p_end}
{p2colreset}{...}

{pstd}
{cmd:stdata360 setup} stores the following in {cmd:r()} when the private
Python is ready:

{synoptset 22}{...}
{synopt:{cmd:r(status)}}{cmd:ready} (just built) or {cmd:already} (it was
complete; nothing was changed){p_end}
{synopt:{cmd:r(home)}}the folder of the private Python{p_end}
{synopt:{cmd:r(python_exec)}}full path of the private Python{p_end}
{synopt:{cmd:r(python_version)}}its version{p_end}
{synopt:{cmd:r(pyxcore_version)}}the py-xcore version in it{p_end}
{synopt:{cmd:r(log)}}full path of the log{p_end}
{synopt:{cmd:r(uv)}}the {cmd:uv} program that setup used{p_end}
{synopt:{cmd:r(restart_needed)}}1 when Python had already started in the
session, so the restart before {cmd:stdata360 check} is required; 0 when it
is only advised (a number){p_end}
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
{cmd:setup}, {cmd:check} or {cmd:get}, {cmd:setup} or {cmd:check} was given
a word or an option, an option of {cmd:get} is missing or not valid, a word comes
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
not version 0.9.0.{p_end}
{synopt:{cmd:8366}}{cmd:download_failed}. The download failed. Your request may
be fine. Try again later. If the service could not be reached, check your
internet connection. The message also shows what py-xcore reported.{p_end}
{synopt:{cmd:8367}}{cmd:transfer_failed}. The table could not be copied
exactly: a column that is not text, a missing cell, a text longer than 2045
bytes, a text that holds a NUL character (an invisible character with code
0), a column name that is not a valid Stata name, is a name Stata reserves
(such as {cmd:_all} or {cmd:str5}), or is repeated, row labels that are not
plain row numbers, or a copy that failed or came out incomplete. A byte is a unit of computer storage: a plain letter or
digit takes one byte, a letter with an accent takes two or more.{p_end}
{synopt:{cmd:8368}}{cmd:setup_unavailable}. {cmd:stdata360 setup} runs on a
Mac only, for now. The message shows the steps to set up Python by
hand.{p_end}
{synopt:{cmd:8369}}{cmd:setup_failed}. {cmd:stdata360 setup} could not finish:
{cmd:uv} could not be installed (the message shows the one line to type in
Terminal), a step of the install failed (the message names it), or the
folder's name holds a character setup cannot use or is not a full path,
another setup is running in the same folder, the folder holds a {cmd:python}
or {cmd:cache} folder that setup did not make, or Stata cannot find your home
folder or write a temporary file. Details are in {cmd:setup.log}. Type {cmd:stdata360 setup} again after fixing the
cause.{p_end}
{synopt:{cmd:8370}}{cmd:python_other_started}. Python has already started in
this Stata session, so Stata cannot switch Python now: {cmd:check} or
{cmd:get} found another Python running while a private Python is ready, or
{cmd:setup} found Stata using the private Python it would rebuild. Nothing
was changed. Restart Stata, then type the command again.{p_end}
{synopt:{cmd:8371}}{cmd:request_refused}. A code, key, dataset, agency or
start period in the request may be wrong. The message points to the part to
check and shows what py-xcore reported. Codes must match exactly, including
capital letters. This case used code 8366 before.{p_end}
{synopt:{cmd:8372}}{cmd:no_data}. Data360 has no data for this valid request.
Try other years in {opt start()} or another {opt key()}. No frame is
created.{p_end}
{synopt:{cmd:7102}}Not a planned failure. This is Stata's own code for an
unexpected Python error. It is a defect. Please
{help stdata360##problems:report it}.{p_end}
{synoptline}
{p2colreset}{...}

{pstd}
For codes 8361 to 8365 and 8368 to 8370, the message says what was found,
what is needed, and the exact next command for you to type. On a Mac, the
messages for codes 8361, 8362, 8364 and 8365 give
"Easiest: type stdata360 setup" as the first suggestion. See {help stdata360##setup:Setting up Python}.


{marker after}{...}
{title:What a failure leaves behind}

{pstd}
Nothing. After any failure there is no new frame and no partly filled frame.
Your current data, your current frame, your other frames and your settings
are as they were before the command. This also holds for code 7102. You can
correct the problem and run the command again. One exception: if
{cmd:stdata360 check} or {cmd:stdata360 get} switched Stata to the private
Python before the failure, that switch stays for the rest of the session (see
{help stdata360##switch:the automatic switch}).

{pstd}
A second exception: a failed {cmd:stdata360 setup} can leave a partly built
folder {cmd:~/.local/share/stdata360} and its {cmd:setup.log}. A partly built
Python is never used. Type {cmd:stdata360 setup} again to rebuild it, or
delete the folder.


{marker limits}{...}
{title:Pilot limits}

{phang}
o Text columns only. Every column arrives as text. A table that holds
anything else is refused with code 8367 (see
{help stdata360##failures:Failure codes}). Nothing is renamed or converted.

{phang}
o One tested query that returns data: the Kenya example. Other values are
passed to the library as text.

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
o The test service only, and py-xcore 0.9.0 only.

{phang}
o {cmd:stdata360 setup} on a Mac only. There is no option to remove the
private Python: delete its folder.


{marker versions}{...}
{title:Tested and not verified versions}

{pstd}
Tested. The pilot has run with exactly this combination:

{synoptset 12}{...}
{synopt:Stata}StataNow 19.5 MP (build of 3 June 2026) on macOS, Apple
Silicon{p_end}
{synopt:Python}Python 3.13.13, in a {cmd:uv} environment; and Python
3.13.14, installed by {cmd:stdata360 setup} with {cmd:uv} 0.12.0{p_end}
{synopt:Library}py-xcore 0.9.0, installed from its release zip
{cmd:github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip} (commit
{cmd:0c43e68}){p_end}
{synopt:With}The versions in the release's {cmd:constraints.txt}, including
pysdmx 1.23.0, pandas 3.0.5, pyarrow 24.0.0, numpy 2.2.6 and httpx 0.28.1.
Other versions may return the table differently.{p_end}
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
o Python 3.11, 3.12 and 3.14. They are inside the supported range, but
{cmd:stdata360} has not run with them.

{phang}
o {cmd:stdata360 setup} on an Intel Mac, and behind a proxy or a company
network.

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
Two decisions are still open with the project team. For each one the pilot
uses a placeholder: a stand-in value that a later version may change.

{phang}
1. Which Python release of the library users will install. Partly settled:
py-xcore now has public release tags, and {cmd:stdata360 setup} installs the
zip of release 0.9.0 from {cmd:github.com/tonyfujs/py-xcore}. The library is
not on PyPI. The library's own description names {cmd:WB-DECIS/py-xcore} as
its home; which of the two is the release source is still open.

{phang}
2. The settings of the production service. Placeholder: the address of the
test service only, with no option to change it.

{phang}
{bf:Settled.} Stata uses separate codes for a refused request (8371), a valid
request with no data (8372), and a service failure (8366). For errors from
py-xcore, the message says what happened and includes the library's own
text. An unexpected Python error keeps Stata's own code, 7102.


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

