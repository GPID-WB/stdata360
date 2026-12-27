{smcl}
{* *! version 0.7.0  26dec2026}{...}
{vieweralsosee "[D] frames intro" "help frames intro"}{...}
{vieweralsosee "[P] PyStata integration" "help python"}{...}
{vieweralsosee "[R] net" "help net"}{...}
{viewerjumpto "Start here" "stdata360##start"}{...}
{viewerjumpto "Options for choose" "stdata360##choose"}{...}
{viewerjumpto "Pilot notice" "stdata360##pilot"}{...}
{viewerjumpto "Syntax" "stdata360##syntax"}{...}
{viewerjumpto "Description" "stdata360##description"}{...}
{viewerjumpto "Finding datasets and codes" "stdata360##finding"}{...}
{viewerjumpto "Download options" "stdata360##options"}{...}
{viewerjumpto "Setting up Python" "stdata360##setup"}{...}
{viewerjumpto "If setup is not available" "stdata360##manual"}{...}
{viewerjumpto "Updating the package" "stdata360##update"}{...}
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
{bf:stdata360} {hline 2} Find and download World Bank Data360 data in Stata (pilot)


{marker start}{...}
{title:Start here}

{pstd}
Use {cmd:stdata360 choose} to find data one choice at a time. If this is
your first use, see {help stdata360##setup:Setting up Python}.

{phang}
1. List the datasets from the agency {cmd:WB.DEC}.

{phang2}{stata "stdata360 datasets, agency(WB.DEC)":stdata360 datasets, agency(WB.DEC)}{p_end}

{phang}
2. In Results, click {cmd:DF_WDI_POPULATION} to open {cmd:choose} for the
population dataset. Click {cmd:K}, then {cmd:KEN} (Kenya), then {cmd:POP}
(Population). For sex, age and urbanization, click {cmd:_T} each time.

{phang}
3. Persons and Annual are marked "only option". Each is the one code
with data for that column after your other choices. The download command
includes it for you. Click {bf:Download} beside the count to bring the rows
into a new frame, a separate table in Stata memory.

{phang}
4. Stata names the new frame, such as {cmd:data360_1}. Your open data stay as
they are. Type {cmd:frame change data360_1} to work with the new table, and
{cmd:frame change default} to go back.

{pstd}
Each link carries all the choices it needs, so an older link still works.
Data360 counts the rows at the time of each screen. Only {bf:Download}
downloads data. The link is offered for 1 to 200,000 rows. With more rows
or a command too long for a link, the printed download command still works.
If Stata says that Data360 did not report the number of rows, or does not say
which codes hold data, the selection may still have data.

{pstd}
{bf:Use a dialog box.} Open {stata "db stdata360":db stdata360}. Click
{bf:List datasets}, select a dataset, then choose codes from the list.
{bf:Choose} sets the code, {bf:Add} adds one and {bf:Keep all} keeps the
whole column. If you edit the years, the first press of {bf:Download} or
{bf:Copy} refreshes the count. Check it and press again. {bf:Download}
prints the command in Results. {bf:Copy} copies it for use in a do-file,
a file of Stata commands, even above the 200,000-row limit.

{pstd}
{bf:Use the full list.} Use {help stdata360##finding:stdata360 describe}
to look up columns or the full official list of codes, including when
writing a do-file. It is also linked from each {cmd:choose} screen.

{pstd}
Links and the dialog work in Stata's own windows. The Stata extensions in
Positron and VS Code show plain text. There, or in Stata without windows,
open the dataset by typing

{phang2}{cmd:stdata360 choose, agency(WB.DEC) dataflow(DF_WDI_POPULATION)}{p_end}

{pstd}
Use the command printed at the bottom of each {cmd:choose} screen.
Replace {cmd:<code>} with the code you want. Use {cmd:///} to continue a
line in a do-file or editor. In Stata's Command window, type it all on one
line without {cmd:///}.


{marker pilot}{...}
{title:Pilot notice}

{pstd}
This is pilot version 0.7.0 for trying out with colleagues. It is not a release.

{phang}
o It uses only the Data360 test service, at
{cmd:https://idpms-qa.worldbank.org/disseminate/sdmx}. A test service is a
version of the service kept for trials. It is not the production service,
which is the one the public uses. You cannot choose another service.

{phang}
o You need access to the test service and py-xcore 0.9.0. py-xcore is a
Python library, reusable code that makes all requests to Data360. On a Mac,
{help stdata360##setup:Setting up Python} puts it in a private Python.

{pstd}
The commands, options and results may change as py-xcore develops.
Read this help file after each update.


{marker syntax}{...}
{title:Syntax}

{pstd}
Choose codes and build a download command

{p 8 17 2}
{cmd:stdata360 choose}{cmd:,} {opt agency(string)} {opt dataflow(string)}
[{opt filters(string)} {opt start(string)} {opt end(string)}
{opt column(string)} {opt keep(string)} {opt add} {opt letter(string)}
{opt search(string)}]

{pstd}
Open the dialog box

{p 8 17 2}
{cmd:db stdata360}

{pstd}
List datasets

{p 8 17 2}
{cmd:stdata360 datasets} [{cmd:,} {opt agency(string)} {opt frame(string)}]

{pstd}
List columns in a dataset or codes in one column

{p 8 17 2}
{cmd:stdata360 describe}{cmd:,} {opt agency(string)} {opt dataflow(string)}
[{opt column(string)} {opt all} {opt frame(string)}]

{pstd}
Download one table into a new frame

{p 8 17 2}
{cmd:stdata360 get}{cmd:,} {opt agency(string)} {opt dataflow(string)}
{c -(}{opt filters(string)} | {opt key(string)}{c )-} [{opt start(string)}
{opt end(string)} {opt frame(string)}]

{pstd}
Set up a private Python with py-xcore (Mac)

{p 8 17 2}
{cmd:stdata360 setup}

{pstd}
Check the setup

{p 8 17 2}
{cmd:stdata360 check}

{synoptset 20}{...}
{synopthdr}
{synoptline}
{synopt:{opt agency(string)}}the agency that owns the dataset{p_end}
{synopt:{opt dataflow(string)}}the dataset, which Data360 calls a
dataflow{p_end}
{synopt:{opt filters(string)}}the names and codes that pick the series{p_end}
{synopt:{opt key(string)}}the series key: codes that pick the series{p_end}
{synopt:{opt start(string)}}the first period to download{p_end}
{synopt:{opt end(string)}}the last period to download{p_end}
{synopt:{opt column(string)}}the column whose codes to show{p_end}
{synopt:{opt keep(string)}}columns to keep in full in {cmd:choose}{p_end}
{synopt:{opt add}}add the next code in {cmd:choose}{p_end}
{synopt:{opt letter(string)}}show names starting with this letter{p_end}
{synopt:{opt search(string)}}find a code or name in {cmd:choose}{p_end}
{synopt:{opt all}}include the full official list with {opt column()}{p_end}
{synopt:{opt frame(string)}}the name of a new frame for the listing or data{p_end}
{synoptline}
{p2colreset}{...}
{pstd}
For {cmd:get}, give exactly one of {opt filters()} and {opt key()}.
For {cmd:describe}, use {opt all} only with {opt column()}.
{cmd:stdata360 setup} and {cmd:stdata360 check} take no arguments or options.


{marker description}{...}
{title:Description}

{pstd}
Data360 is the World Bank's platform for development data. {cmd:stdata360}
runs py-xcore in a separate Python program. It uses the private Python
when setup is complete. Otherwise it uses the Python that Stata is set to.
It can run while Python is already running inside Stata. See
{help stdata360##setup:Setting up Python}.

{pstd}
{cmd:stdata360 check} looks at your setup and reports it: the Stata version,
the Python it ran and its version, and whether py-xcore is installed and is
the tested version. It contacts no service. When something is missing, it
says what was found, what is needed, and the exact
next command for you to type. It then stops with a return code of its own. A
return code is the number Stata shows as {cmd:r(#)} when a command stops with
an error. See {help stdata360##failures:Failure codes}.

{pstd}
{cmd:stdata360 get} asks py-xcore for one table from Data360 and copies it
into a new frame. A frame is a separate table in Stata memory. It sits beside
the data you already have open and does not replace them. See
{help frames intro}.

{pstd}
Before the download, {cmd:get} checks the options, reserves the frame
and checks Python. If Data360 reports no rows, it stops with code 8372.
Stata reads the rows from a temporary data file and shows the new frame
only when the copy is complete. The frame keeps the order and names of
the columns. It is unsaved, and you stay in your current frame.

{pstd}
The command keeps the numbers that py-xcore delivers. A measure is a
column of values such as {cmd:OBS_VALUE}. A text measure with no list of
codes becomes a number column if it has at least one nonblank entry and
every nonblank entry is a number Stata can store. If an entry such as
{cmd:<0.1} prevents the conversion, the whole measure stays text. The
command names the column and shows the first entry that it could not
convert. Codes such as {cmd:01} stay text, with their leading zeros.

{pstd}
A {cmd:TIME_PERIOD} column with four-digit years and optional blanks holds
numbers. Periods written as quarters or months stay text. A blank cell
becomes {cmd:.} in a number column and {cmd:""} in a text column.

{pstd}
When Data360 defines a column as {cmd:Float}, py-xcore delivers about seven
digits of precision. Stata usually stores these numbers in a {cmd:float}.
Stata uses a {cmd:double}, which holds about 16 digits, if the column has a
number too large or too close to zero for a {cmd:float} to keep. It keeps the
numbers py-xcore delivered, with the precision they already had.


{marker finding}{...}
{title:Finding datasets and codes}

{pstd}
{cmd:stdata360 datasets} lists the agency, dataset code, version and name.
Give the exact agency code in {opt agency()}, including capital letters.
Stata asks for all agencies if you omit {opt agency()} or type {cmd:agency(*)}.
On 25 December 2026, {cmd:WB.DEC}, {cmd:WB.DEC.IG} and {cmd:TN1} could be
listed. The full list and the list for {cmd:WB.DEC.DG} could not be read.
One incomplete entry can prevent py-xcore from reading a list (py-xcore
issue 60). Ask for one agency or use {cmd:stdata360 choose} or
{cmd:stdata360 describe} for a dataset whose code you know.

{pstd}
{cmd:stdata360 describe} needs the exact {opt agency()} and {opt dataflow()}.
It lists the columns and shows which ones {opt filters()} accepts. A
dimension identifies a series or period, such as country or year. A measure
holds values, and an attribute gives details such as the status of a value.
Dimensions appear in the order used in {opt key()}, followed by measures
and attributes. If Data360 gives a period with data, the dates are shown.

{pstd}
A dataset link opens {cmd:choose} for its latest version. In {cmd:describe},
a column link opens its codes. You can also give the column in {opt column()}.

{pstd}
By default, {opt column()} shows the codes that Data360 reports as having
data. A code has data if there is at least one row for it, even if the
value is missing. Codes that have data one by one may have none together.
With {opt all}, the official list is shown and codes are marked
{cmd:(has data)} or {cmd:(no data)} when Data360 can tell. Up to 300 codes
are shown. Use {opt frame()} to keep the full result.

{pstd}
When availability is not known, Stata shows the official list if you ask
for a column's codes. The dataset may have data. A confirmed count of zero
means no data. In that case Stata also shows the official list, with a note.
Data360 does not report which codes have data for measures or attributes.
If Data360 reports data for a code outside the official list, Stata shows it
with a blank name and a warning. {opt filters()} refuses that code.

{pstd}
{opt frame(string)} saves the list in a new frame as well as showing it.
Use a valid, unused Stata name that does not start with two underscores.
Omitting {opt frame()} or giving it an empty value leaves the result only
in Results. You stay in your current frame.

{phang}
o {cmd:datasets} saves {cmd:agency}, {cmd:dataflow}, {cmd:version} and
{cmd:name}, sorted by agency, dataset code and version.

{phang}
o {cmd:describe} saves {cmd:column}, {cmd:name}, {cmd:role},
{cmd:in_filters}, {cmd:codes} and {cmd:codes_with_data}.
{cmd:in_filters} is 1 when {opt filters()} accepts the column and 0 otherwise.
{cmd:codes} counts the official codes and is missing without a list.
{cmd:codes_with_data} counts the codes Data360 reports as having data.

{phang}
o {cmd:describe} with {opt column()} saves {cmd:code}, {cmd:name} and
{cmd:has_data}, sorted by code. {cmd:has_data} is 1 for a code with data and
0 for a code with none.

{pstd}
{cmd:has_data} and {cmd:codes_with_data} are missing ({cmd:.}) when Data360
does not say. Number columns in these frames are stored as {cmd:double}.
Codes stay text. A name is blank when Data360 gives none.


{marker choose}{...}
{title:Options for stdata360 choose}

{pstd}
Give {opt agency()} and {opt dataflow()} to open a known dataset. A dataflow
is Data360's name for a dataset. {opt filters()}, {opt start()} and
{opt end()} work as in {help stdata360##options:stdata360 get}.

{phang}
{opt column(string)} opens the list of codes that have data with the
other choices. Use a column with an official code list that identifies a
series, such as {cmd:REF_AREA}. Without {opt column()}, the first column
still open is shown.

{phang}
{opt keep(string)} lists columns to keep in full, separated by spaces.

{phang}
{opt add} makes the next code add to the codes already chosen in the column.

{phang}
{opt letter(string)} shows names starting with one letter (A to Z), or use
{cmd:letter(other)} for names outside those groups.

{phang}
{opt search(string)} shows names or codes that contain the text. It ignores
capital letters and accents. Use {opt search()} or {opt letter()}, one at
a time. When there are over 40 codes, use a first letter or the search
command above the list. At most 300 codes are shown at a time.

{pstd}
{opt add}, {opt letter()} and {opt search()} need {opt column()}. To use
{opt add}, first choose a code in {opt filters()} for that column.
Use each column only once, in {opt keep()} or {opt filters()}.
{opt keep()} takes the same kind of column as {opt column()}.

{pstd}
In {cmd:choose} and {cmd:get}, the short forms are {cmd:a} for {opt agency()},
{cmd:d} for {opt dataflow()}, {cmd:f} for {opt filters()}, {cmd:st} for
{opt start()} and {cmd:e} for {opt end()}, plus {cmd:c}, {cmd:k} and {cmd:l}
for {opt column()}, {opt keep()} and {opt letter()} in {cmd:choose} and
{cmd:k} for {opt key()} in {cmd:get}.


{marker options}{...}
{title:Options for stdata360 get}

{phang}
{opt agency(string)} is the code of the agency that owns the dataset. In the
tested example it is {cmd:WB.DEC}.

{phang}
{opt dataflow(string)} is the code of the dataset. Data360 calls a dataset a
dataflow. In the tested example it is {cmd:DF_WDI_POPULATION}.

{phang}
{opt filters(string)} picks series by name. Write a name, an equals sign,
and one or more codes, as in {cmd:filters(REF_AREA=KEN COL SEX=F)}. Spaces or
commas can separate the words. Match the dataset's names and codes exactly,
including capital letters. Use plain codes without quotes or operators such
as {cmd:ne:}. Give each name once. A wrong name brings up the available
names. A column can be used in {opt filters()} if it has an official list
of codes, whether it is a dimension, measure or attribute. Look for
{cmd:filters(): yes} in {cmd:describe}. The exception is {cmd:TIME_PERIOD},
which uses {opt start()} and {opt end()}. For a column without a code list,
download first and then use {helpb keep:keep if}.

{phang}
{opt key(string)} is the series key. It is a list of codes, with a dot
between them, that picks the series you want. In the tested example it is
{cmd:KEN.POP._T._T._T.PS.A}. Its seven codes are, in order: the country
({cmd:KEN}, Kenya), the indicator ({cmd:POP}, population), sex, age and
urbanization (each {cmd:_T}, the total), the unit of measure ({cmd:PS}), and
the frequency ({cmd:A}, yearly). Use {cmd:key(*)} to ask for the whole
dataset. It can be large and can take a long time to download.

{phang}
{opt start(string)} and {opt end(string)} set the first and last periods to
download, including those periods. If a bound is omitted, that end of the
range is open. For yearly data, give years such as {cmd:start(2015)} and
{cmd:end(2020)}. When you give dates, a year counts only if the full year
lies inside the dates you asked for.

{phang}
{opt frame(string)} gives the new frame a valid, unused Stata name. Names
that begin with two underscores ({cmd:__}) are reserved. If you omit
{opt frame()}, the command picks the first free name in the list
{cmd:data360_1}, {cmd:data360_2}, and so on. It shows the name and stores it
in {cmd:r(frame)}. To see the frames you have, type
{stata "frames dir":frames dir}.

{pstd}
Each query option can hold up to 5,000 bytes. See
{help stdata360##failures:Failure codes} for what a byte is.


{marker setup}{...}
{title:Setting up Python}

{pstd}
On a Mac, type

{p 12 12 2}
{stata "stdata360 setup":stdata360 setup}

{pstd}
Then type {cmd:stdata360 check} in the same session. When the report ends
with "The setup is ready", you can download. This is the easiest way, and
the first one to try.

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
({cmd:~} is your home folder). This includes {cmd:setup.log}. Setup also
uses temporary files. It leaves your Stata and Terminal settings alone.

{pstd}
{bf:Size and time.} About 270 MB on disk for Python and its libraries, plus
about 70 MB for files that help commands start faster. The first setup
downloads about 100 to 200 MB and can take a few minutes.

{pstd}
{bf:Running it again.} Setup downloads nothing if the private Python is
complete and matches the version needed. It prepares the faster start
files if needed. When they are already ready, setup says "already set up".
If Python is incomplete or the required version or chip type differs,
setup builds it again.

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

{pstd}
{bf:If Stata has started the private Python.} Setup stops with code 8370
to avoid rebuilding a Python in use. Restart Stata, then type
{cmd:stdata360 setup}.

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

{p 0 0 0}
{cmd:uv pip install --python "<path to python>" 'py-xcore @ https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip' -c https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt}{p_end}

{pmore}
The first address is the zip file of py-xcore's release 0.9.0 on GitHub.
The address after {cmd:-c} gives {cmd:uv} the list of tested library versions.
The separate program ignores two settings that add folders where
Python looks for libraries: {cmd:PYTHONPATH} and Stata's
{cmd:python set userpath}. Install py-xcore in the Python itself, or use
{cmd:stdata360 setup}.

{phang}
3. Point Stata to that Python. Type the line below with the full path of the
Python from step 1. Add {cmd:, permanently} at the end if Stata should
remember it. Otherwise, type the line again in each new session.

{p 12 12 2}
{cmd:python set exec "<path to python>"}

{phang}
4. Type {stata "stdata360 check":stdata360 check}. When the report ends with
"The setup is ready", you can download.

{pstd}
If Stata already uses a suitable Python with py-xcore 0.9.0 and its tested
libraries, go straight to step 4. If Python has already started and you need
to change the one Stata is set to, restart Stata before typing
{cmd:python set exec}. On a Mac, a complete private Python from
{cmd:stdata360 setup} takes precedence: delete its folder to use your own.


{marker update}{...}
{title:Updating the package}

{pstd}
Install again from the same place with {cmd:replace}. On a Mac, type
{cmd:stdata360 setup} once after the update. It saves files that Python
would otherwise prepare each time. Each Python-based command started about
0.7 seconds faster on the Mac used for the measurement. Preparing these
files needs 128 MB free and uses about 70 MB more on disk. Setup downloads
nothing for a complete private Python. If the files cannot be prepared,
commands work as before. Then type {cmd:stdata360 check}.

{title:Updating from 0.4.0}

{pstd}
Install the package again from the same place with {cmd:replace}, then type
{cmd:stdata360 check}. You can do this in the same Stata session. If the
check passes, you can use the Python already set up.

{pstd}
{cmd:OBS_VALUE} and yearly {cmd:TIME_PERIOD} now hold numbers in the Kenya
example. The old line {cmd:keep if TIME_PERIOD == "2020"} stops with a type
error because it compares a number to text. Use
{cmd:keep if TIME_PERIOD == 2020}. Remove any {cmd:destring} step used to
convert those columns.

{pstd}
{opt start()} and {opt frame()} are now optional. {opt filters()} and
{opt end()} are new. The download now stores {cmd:r(filters)}, {cmd:r(end)}
and {cmd:r(text_measures)}.

{pstd}
If you set up Python by hand: the separate program ignores two settings that
add folders where Python looks for libraries: {cmd:PYTHONPATH} and Stata's
{cmd:python set userpath}. Install py-xcore in the Python itself, or use
{cmd:stdata360 setup}.


{marker examples}{...}
{title:Examples}

{pstd}Check the setup{p_end}
{phang2}{stata "stdata360 check":. stdata360 check}{p_end}

{pstd}
Use {help stdata360##start:Start here} for the click path. To download
Kenya's total population for 2015 to 2020 in a do-file, use the full
command with the years added.{p_end}
{phang2}{cmd:. stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) filters(REF_AREA=KEN INDICATOR=POP SEX=_T AGE=_T URBANIZATION=_T UNIT_MEASURE=PS FREQ=A) start(2015) end(2020)}{p_end}

{pstd}
Choose the same data by key and name the new frame {cmd:kenya}.{p_end}
{phang2}{cmd:. stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) key(KEN.POP._T._T._T.PS.A) start(2015) end(2020) frame(kenya)}{p_end}

{pstd}
Browse the first rows while staying in your current frame.{p_end}
{phang2}{cmd:. frame kenya: list TIME_PERIOD OBS_VALUE in 1/5}{p_end}

{pstd}
Use {cmd:key(*)} for a whole dataset. Try it with milled rice. A whole
dataset can be large and need a lot of memory.{p_end}
{phang2}{cmd:. stdata360 get, agency(TN1) dataflow(MILLED_RICE) key(*)}{p_end}

{pstd}
Save the official indicator list for the Poverty and Inequality Platform
and find names that contain the word {cmd:poverty}.{p_end}
{phang2}{cmd:. stdata360 describe, agency(WB.DEC.DG) dataflow(DF_PIP) column(INDICATOR) all frame(codes)}{p_end}
{phang2}{cmd:. frame codes: list if strpos(lower(name), "poverty")}{p_end}


{marker results}{...}
{title:Stored results}

{pstd}
{cmd:stdata360 check} stores the following in {cmd:r()} when the check
passes. All are text.

{synoptset 22}{...}
{synopt:{cmd:r(version)}}version of {cmd:stdata360}{p_end}
{synopt:{cmd:r(stata_version)}}version of Stata{p_end}
{synopt:{cmd:r(python_version)}}version of the Python that the check ran{p_end}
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
comes from neither the tested zip nor the tested commit; empty otherwise.{p_end}
{synopt:{cmd:r(note)}}{cmd:python_untested} when Python is in the supported
range but is not 3.13; empty otherwise{p_end}
{p2colreset}{...}

{pstd}
{cmd:stdata360 setup} stores the following in {cmd:r()} when the private
Python is ready:

{synoptset 22}{...}
{synopt:{cmd:r(status)}}{cmd:ready} (just built) or {cmd:already} (Python
was complete, possibly with new files for faster starts){p_end}
{synopt:{cmd:r(home)}}the folder of the private Python{p_end}
{synopt:{cmd:r(python_exec)}}full path of the private Python{p_end}
{synopt:{cmd:r(python_version)}}its version{p_end}
{synopt:{cmd:r(pyxcore_version)}}the py-xcore version in it{p_end}
{synopt:{cmd:r(log)}}full path of the log{p_end}
{synopt:{cmd:r(uv)}}the {cmd:uv} program that setup used, empty if Python was
already complete{p_end}
{p2colreset}{...}

{pstd}
{cmd:stdata360 choose} creates no frame. It stores the following in {cmd:r()}:

{synoptset 22}{...}
{synopt:{cmd:r(N)}}row count, missing ({cmd:.}) if Data360 did not report it{p_end}
{synopt:{cmd:r(filters)}}filters chosen so far, without "only option" codes{p_end}
{synopt:{cmd:r(command)}}the full download command, empty if unavailable{p_end}
{synopt:{cmd:r(agency)}}agency requested{p_end}
{synopt:{cmd:r(dataflow)}}dataset requested{p_end}
{synopt:{cmd:r(endpoint)}}address of the service that was used{p_end}
{synopt:{cmd:r(version)}}version of {cmd:stdata360}{p_end}
{synopt:{cmd:r(pyxcore_version)}}version of py-xcore used{p_end}
{synopt:{cmd:r(python_version)}}version of Python used{p_end}
{p2colreset}{...}

{pstd}
{cmd:stdata360 datasets} and {cmd:stdata360 describe} store the following
in {cmd:r()} when the listing succeeds:

{synoptset 22}{...}
{synopt:{cmd:r(N)}}number of rows in the full listing, including codes
that do not fit in Results{p_end}
{synopt:{cmd:r(frame)}}name of the new frame, empty without {opt frame()}{p_end}
{synopt:{cmd:r(agency)}}agency requested, empty for a list of all agencies{p_end}
{synopt:{cmd:r(endpoint)}}address of the service that was used{p_end}
{synopt:{cmd:r(pyxcore_version)}}version of py-xcore used{p_end}
{synopt:{cmd:r(python_version)}}version of Python used{p_end}
{synopt:{cmd:r(version)}}version of {cmd:stdata360}{p_end}
{p2colreset}{...}

{pstd}
{cmd:stdata360 describe} also stores:

{synoptset 22}{...}
{synopt:{cmd:r(dataflow)}}dataset requested{p_end}
{synopt:{cmd:r(column)}}column requested, empty for the list of columns{p_end}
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
{synopt:{cmd:r(key)}}the series key, empty when omitted{p_end}
{synopt:{cmd:r(filters)}}the filter text Stata passes to the separate
program, empty when omitted{p_end}
{synopt:{cmd:r(start)}}the first period requested, empty when omitted{p_end}
{synopt:{cmd:r(end)}}the last period requested, empty when omitted{p_end}
{synopt:{cmd:r(text_measures)}}names of measures that stayed text because
an entry could not be converted, separated by spaces. Empty if none{p_end}
{synopt:{cmd:r(endpoint)}}address of the service that was used{p_end}
{synopt:{cmd:r(pyxcore_version)}}installed version of py-xcore{p_end}
{synopt:{cmd:r(python_version)}}version of the Python that the download ran{p_end}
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
{synopt:{cmd:198}}{cmd:syntax}. A subcommand or option is missing or invalid.
{cmd:describe} needs {opt agency()} and {opt dataflow()} and accepts
{opt all} only with {opt column()}. An option with only spaces counts as
omitted for either listing command. {cmd:get} needs {opt agency()},
{opt dataflow()} and exactly one of {opt key()} and {opt filters()}.
{cmd:choose} needs {opt agency()} and {opt dataflow()}. See the
{help stdata360##choose:options for choose} for which options go together.
Each query option must be valid UTF-8 (the way Stata reads text)
and no longer than 5,000 bytes. Give {opt frame()} a valid Stata name
without two underscores at the start. This is Stata's standard code.{p_end}
{synopt:{cmd:110}}{cmd:frame_exists}. The frame named in {opt frame()}
already exists. Nothing is downloaded. Choose another name, or drop the frame
first. This is Stata's standard code.{p_end}
{synopt:{cmd:8361}}{cmd:python_unavailable}. Stata finds no Python on this
computer.{p_end}
{synopt:{cmd:8362}}{cmd:python_unsupported}. The Python that Stata is set to is
outside the range 3.11 to 3.14.{p_end}
{synopt:{cmd:8363}}{cmd:handoff_unavailable}. The package's own Python file,
{cmd:stdata360_handoff.py}, is missing, is unreadable, or comes from another
version of the package than the command. Install the package again with
{cmd:net install stdata360, replace from("<folder or web address>")}, from
the place you installed it from, then type {cmd:stdata360 check}.{p_end}
{synopt:{cmd:8364}}{cmd:pyxcore_missing}. The selected Python could not load
py-xcore.{p_end}
{synopt:{cmd:8365}}{cmd:pyxcore_untested}. py-xcore is installed, but it is
not version 0.9.0.{p_end}
{synopt:{cmd:8366}}{cmd:download_failed}. The service call failed or returned
an answer the program could not use. If py-xcore cannot read the full list
of datasets, try one agency. If it cannot read that agency's list, try
describing a known dataset. For a connection failure, check your internet
connection and try again later.{p_end}
{synopt:{cmd:8367}}{cmd:transfer_failed}. Stata has no room for another frame
or the table could not be copied exactly. The message may report a copy that
failed, an unsupported kind of column, a number Stata cannot store safely,
or a coded column delivered as numbers that may have lost leading zeros.
The command needs usable column definitions, plain row numbers and between
1 and 32,767 columns. Column names must be distinct and use only plain
letters, digits and underscores ({cmd:_}), up to 32 characters. Start a
name with a plain letter or underscore and avoid names Stata reserves, such
as {cmd:_all} or {cmd:str5}. A text cell can hold up to 2045 bytes of valid
text and cannot include NUL, the invisible character with code 0. A byte is
a unit of computer storage. A plain letter or digit takes one byte. A
letter with an accent takes two or more.{p_end}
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
{synopt:{cmd:8370}}{cmd:python_other_started}. {cmd:stdata360 setup} only.
Stata is using the private Python that setup would rebuild. Restart Stata,
then type {cmd:stdata360 setup}.{p_end}
{synopt:{cmd:8371}}{cmd:request_refused}. The request was refused. An agency
can be unknown or have no datasets. {cmd:describe} refuses an unknown
{opt column()} and names the available columns. It also refuses a column
without a list of codes. For {cmd:TIME_PERIOD} it points to {opt start()}
and {opt end()}. {cmd:choose} refuses a column repeated in {opt keep()} or
included in both {opt keep()} and {opt filters()}. It also refuses invalid
names or codes, and names, codes or dates that cannot be used in links.
For {cmd:get}, check the agency, dataset, key, filter names
and codes, or the periods. Match names and codes exactly, including capital
letters.{p_end}
{synopt:{cmd:8372}}{cmd:no_data}. The list of datasets or the list of codes
is empty, or a download request has no rows. For a download, try other
periods or change {opt key()} or {opt filters()}.
{cmd:describe} can still show the structure of an empty dataset.{p_end}
{synopt:{cmd:8373}}{cmd:program_failed}. The separate Python program did not
return a usable result. The message shows the last lines the program wrote,
if available.{p_end}
{synoptline}
{p2colreset}{...}

{pstd}
{cmd:choose} can succeed with zero rows or with the count missing.
A missing count means Data360 did not say. See {cmd:r(N)}.
An interruption uses Stata's code 1.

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
are as they were before the command. You can correct the problem and run
the command again.

{pstd}
A failed {cmd:stdata360 setup} can leave a partly built
folder {cmd:~/.local/share/stdata360} and its {cmd:setup.log}. A partly built
Python is never used. Type {cmd:stdata360 setup} again to rebuild it, or
delete the folder.


{marker limits}{...}
{title:Pilot limits}

{phang}
o No metadata in the data that {cmd:get} downloads. Information about the
dataset, such as its source and units, is not transferred. Variables get no
labels. {cmd:describe} shows the names of columns and codes.

{phang}
o Each download uses a fresh frame. The pilot runs on the test service.

{phang}
o The pilot uses py-xcore 0.9.0.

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
o Windows and Linux. The Windows line that starts the separate Python
program has been written and has yet to be run.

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
o Frequencies other than yearly.

{phang}
o Downloads with {cmd:get} from datasets other than the two tested ones:
Kenya's population ({cmd:WB.DEC}, {cmd:DF_WDI_POPULATION}) and milled rice
({cmd:TN1}, {cmd:MILLED_RICE}). For the listings, the codes with data were
compared with complete downloads of milled rice and of {cmd:DF_WDI_LABOR}.

{phang}
o Pressing Break in the Stata window during a download. The terminal test
uses Ctrl-C to stop the command.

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
text. If the separate program leaves no usable result, Stata gives code 8373.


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
Help: {help frames intro}, {helpb python}, {helpb net}
{p_end}

