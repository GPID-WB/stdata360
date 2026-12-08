// Shared helpers for the stdata360 pilot checks.
// The pilot test do-files load this file; tests/run_pilot_checks.py starts
// them in a fresh Stata session outside the repository.
//   do pilot_common.do          defines the Stata helper programs
//   do pilot_common.do python   also defines the Python guards (needs Python)
version 16
args pilot_common_part

foreach name in pilot_fail pilot_pass pilot_assert_installed pilot_state ///
    pilot_assert_state pilot_capture pilot_assert_message pilot_assert_no_client ///
    pilot_installed_programs {
    capture program drop `name'
}

// Stop the session with a labelled failure that the runner can find in the log.
program define pilot_fail
    version 16
    args label
    display as error "PILOT-FAIL `label'"
    exit 9
end

// Write the pass marker. A test calls this as its last command.
program define pilot_pass
    version 16
    syntax , marker(string) token(string) scenario(string)
    tempname out
    file open `out' using `"`marker'"', write text replace
    file write `out' "PASS `token' `scenario'" _n
    file close `out'
    display as result "PASS: `scenario'"
end

// Prove that this session uses the installed package and nothing else:
// the command, the help file and the Python handoff must all be found inside
// the throwaway install folder. This also catches a same-named file in one of
// the user's personal folders that sits earlier on the search path.
program define pilot_assert_installed
    version 16
    syntax , plus(string) [NOPYthon]
    if `"`c(sysdir_plus)'"' != `"`plus'/"' pilot_fail install_folder_not_throwaway
    capture which stdata360
    if _rc pilot_fail command_not_installed
    local label_ado command
    local label_sthlp help
    local label_py handoff
    foreach file in stdata360.ado stdata360.sthlp stdata360_handoff.py {
        local kind = substr("`file'", strrpos("`file'", ".") + 1, .)
        capture findfile `file'
        if _rc pilot_fail `label_`kind''_not_installed
        if strpos(`"`r(fn)'"', `"`plus'/"') != 1 pilot_fail `label_`kind''_outside_install_folder
    }
    if "`nopython'" == "" {
        // The file Python really imports, not only the file Stata finds.
        python: import sfi, stdata360_handoff; sfi.Macro.setLocal("imported", stdata360_handoff.__file__)
        if strpos(`"`imported'"', `"`plus'/"') != 1 pilot_fail handoff_imported_from_elsewhere
    }
end

// Save a description of what a command must not change: Python settings, the
// search path for commands, the working folder, the frames and their data.
// The description is kept in a string scalar named pilot_state_<name>.
program define pilot_state
    version 16
    args name
    quietly frames dir
    local frames `r(frames)'
    local data
    foreach frame of local frames {
        frame `frame' {
            local signature empty
            if c(k) > 0 {
                quietly datasignature
                local signature `r(datasignature)'
            }
            local data `data' `frame'=`signature',N=`c(N)',k=`c(k)',changed=`c(changed)'
        }
    }
    scalar pilot_state_`name' = "python_exec=" + c(python_exec) ///
        + "|python_userpath=" + c(python_userpath) ///
        + "|adopath=" + c(adopath) ///
        + "|sysdir=" + c(sysdir_stata) + ";" + c(sysdir_base) + ";" + c(sysdir_site) ///
        + ";" + c(sysdir_plus) + ";" + c(sysdir_personal) + ";" + c(sysdir_oldplace) ///
        + "|pwd=" + c(pwd) ///
        + "|current_frame=" + c(frame) ///
        + "|frames=`frames'" ///
        + "|data=`data'" ///
        + "|linesize=" + string(c(linesize)) + "|rmsg=" + c(rmsg) + "|more=" + c(more)
end

// Compare the current state with the description saved under <name>.
program define pilot_assert_state
    version 16
    args name
    tempname before
    scalar `before' = pilot_state_`name'
    pilot_state `name'
    if `before' != pilot_state_`name' {
        display as error "State before:"
        display as text `before'
        display as error "State after:"
        display as text pilot_state_`name'
        pilot_fail state_changed
    }
end

// Run a command and keep what it prints in a text file. The command's return
// code comes back in r(rc), next to the command's own r() results.
program define pilot_capture, rclass
    version 16
    gettoken file command : 0
    quietly log using `"`file'"', text name(pilot_message) replace
    capture noisily `command'
    local rc = _rc
    return add
    return scalar rc = `rc'
    quietly log close pilot_message
end

// Check that a captured message contains a phrase. Line breaks and spaces are
// ignored, because Stata wraps long lines and marks the wrap with "> ".
program define pilot_assert_message
    version 16
    args file phrase
    // String scalars, not macros: without its spaces a phrase can hold a
    // double quote followed by an apostrophe, which would end a macro's quotes.
    tempname text wanted
    scalar `text' = subinstr(fileread(`"`file'"'), char(13), "", .)
    scalar `text' = subinstr(`text', char(10) + "> ", "", .)
    scalar `text' = subinstr(subinstr(`text', char(10), "", .), " ", "", .)
    scalar `wanted' = subinstr(`"`phrase'"', " ", "", .)
    if strpos(`text', `wanted') == 0 {
        display as error `"The message lacks: `phrase'"'
        pilot_fail message_incomplete
    }
end

// Check that no py-xcore client was created and no network call was tried
// since the Python guards were set.
program define pilot_assert_no_client
    version 16
    // Python lines inside a program do not see names made in a do-file.
    python: import __main__; __main__._pilot_report_calls()
    if `client_calls' != 0 pilot_fail client_created
    if `network_calls' != 0 pilot_fail network_used
end

// Define, at the top level, copies of programs that are private to the
// installed ado-file, so that a test can call them directly. Their lines are
// copied from the installed file into a file of their own and run from there.
// Mata functions in an ado-file are private to it too, so with the option
// mata the file's Mata blocks are copied as well. String scalars hold the
// text, not macros, because the ado-file is full of quotes. The caller drops
// the programs (and the Mata functions) when done.
program define pilot_installed_programs
    version 16
    syntax , ado(string) copy(string) names(string) [mata]
    tempname text start length part written
    scalar `text' = char(10) + subinstr(fileread(`"`ado'"'), char(13), "", .)
    scalar `written' = ""
    if "`mata'" != "" {
        scalar `part' = `text'
        scalar `start' = strpos(`part', char(10) + "mata:" + char(10))
        while `start' {
            scalar `part' = substr(`part', `start' + 1, .)
            scalar `length' = strpos(`part', char(10) + "end" + char(10))
            if `length' == 0 pilot_fail mata_block_not_closed
            scalar `written' = `written' + substr(`part', 1, `length' + 4)
            scalar `part' = substr(`part', `length' + 1, .)
            scalar `start' = strpos(`part', char(10) + "mata:" + char(10))
        }
        if `written' == "" pilot_fail mata_block_not_found
    }
    foreach name of local names {
        scalar `start' = strpos(`text', char(10) + "program define `name'" + char(10))
        if `start' == 0 scalar `start' = strpos(`text', char(10) + "program define `name',")
        if `start' == 0 pilot_fail program_`name'_not_found
        scalar `part' = substr(`text', `start' + 1, .)
        scalar `length' = strpos(`part', char(10) + "end" + char(10))
        if `length' == 0 pilot_fail program_`name'_not_found
        scalar `written' = `written' + substr(`part', 1, `length' + 4)
        capture program drop `name'
    }
    scalar `length' = filewrite(`"`copy'"', `written', 1)
    run `"`copy'"'
end

if "`pilot_common_part'" != "python" exit

python:
import socket as _pilot_socket

from sfi import Macro as _PilotMacro

_pilot_client_calls = []
_pilot_network_calls = []
_pilot_creating = []


def _pilot_refuse_network(*args, **kwargs):
    _pilot_network_calls.append(args)
    raise OSError("Pilot check: no network call is allowed here.")


def _pilot_set_guards():
    """Record and refuse every network call, and count every client created."""
    _pilot_socket.getaddrinfo = _pilot_refuse_network
    _pilot_socket.create_connection = _pilot_refuse_network
    _pilot_socket.socket.connect = _pilot_refuse_network
    _pilot_socket.socket.connect_ex = _pilot_refuse_network
    try:
        import py_xcore
    except ImportError:
        return
    for client in {py_xcore.XcoreClient, py_xcore.SdmxClient}:
        if "__init__" in vars(client):
            _pilot_count_creations(client)


def _pilot_count_creations(client):
    original = client.__init__

    def counted(self, *args, **kwargs):
        # A client class calls its parent class; count the creation once.
        if not _pilot_creating:
            _pilot_client_calls.append(type(self).__name__)
        _pilot_creating.append(client.__name__)
        try:
            original(self, *args, **kwargs)
        finally:
            _pilot_creating.pop()

    client.__init__ = counted


def _pilot_prove_guards():
    """Create one client on purpose, so the count is known to work."""
    import py_xcore

    before = len(_pilot_client_calls)
    py_xcore.XcoreClient("http://localhost").close()
    if len(_pilot_client_calls) != before + 1:
        raise AssertionError("The client counter did not see a new client.")
    try:
        _pilot_socket.create_connection(("localhost", 9))
    except OSError:
        pass
    if not _pilot_network_calls:
        raise AssertionError("The network guard did not see a connection attempt.")


def _pilot_report_calls():
    _PilotMacro.setLocal("client_calls", str(len(_pilot_client_calls)))
    _PilotMacro.setLocal("network_calls", str(len(_pilot_network_calls)))
end
