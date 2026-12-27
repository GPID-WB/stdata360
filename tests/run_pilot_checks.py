"""Run the stdata360 pilot checks in fresh Stata sessions outside the repository.

Stata and Python both look in the current folder first, so a session started
in the repository would test the working copy and not an installed package.
This runner therefore gives every Stata session its own working folder inside
a new run folder, points Stata's install folder (PLUS) at an empty folder
there for that session only, and installs the package with ``net install``.

Batch Stata returns success to the shell even when a do-file fails. Each test
do-file writes a pass marker as its last command; a missing marker is a
failure.

Every Stata session also gets ``STDATA360_HOME`` inside the run folder, so the
real ``~/.local/share/stdata360`` (stdata360's private Python) never affects a
case and is never changed. Where a case needs a complete private Python
without downloads, the runner builds a stand-in using the tested Python.
Setup tests get their own library copies, so compiling cannot write to the
tested Python. The runner compares that environment before and after.

Example:
    python tests/run_pilot_checks.py --case install check \
        --stata <stata program> --python <tested python> \
        --run-dir <new empty folder outside the repository>

Offline cases: install, check, guidance, list-offline, dialog-offline, get-offline,
get-preserve, regression, setup-offline, setup-full-offline, setup-compile-offline,
sessions, hosted and choose-offline (follow links with a guarded stand-in).
Live cases need --live: choose-live (follow links and compare each screen with
independent py-xcore answers), list-live, get-live and setup-live (downloads
uv's Python and py-xcore, about 270 MB, into the run folder).

Request dialog-window explicitly to test in a separate Mac window.

To add a case, write a function that takes a ``Context`` and returns a list of
``Outcome`` and register it with ``@case("<name>")``. Cases that start Stata
build a list of ``Session`` and pass it to ``run_sessions``.
"""

from __future__ import annotations

import json
import os
import platform
import re
import secrets
import shlex
import shutil
import subprocess
import sys
import time
import urllib.request
from argparse import ArgumentParser, Namespace
from collections.abc import Callable
from dataclasses import dataclass, field
from importlib.metadata import distributions
from pathlib import Path

REPOSITORY = Path(__file__).resolve().parents[1]
TESTS = REPOSITORY / "tests"
PACKAGE = "stdata360"
HANDOFF = f"{PACKAGE}_handoff.py"
SESSION_TIMEOUT = 600
FAILURE_LABEL = "PILOT-FAIL"
ENVIRONMENT_KEYS = (
    "stata_version", "edition_real", "born_date", "os", "osdtl", "machine_type",
    "python_exec", "python_userpath", "sysdir_plus", "sysdir_personal", "adopath",
)
PERMANENT_KEYS = ("python_exec", "python_userpath", "sysdir_plus", "sysdir_personal", "adopath")
# Libraries whose versions decide what the downloaded table looks like.
DEPENDENCIES = ("py-xcore", "pysdmx", "pandas", "pyarrow", "numpy", "httpx")
READY_FILE = "stdata360-ready"
CONSTRAINTS = "https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt"
SYSTEM_PATH = "/usr/bin:/bin:/usr/sbin:/sbin"
# The user's real folder for stdata360's private Python. No session may use it.
REAL_HOME = Path.home() / ".local" / "share" / "stdata360"
# Web traffic sent to a closed local port: downloads fail at once, offline.
NO_NETWORK = {"https_proxy": "http://127.0.0.1:9", "HTTPS_PROXY": "http://127.0.0.1:9",
              "all_proxy": "http://127.0.0.1:9", "ALL_PROXY": "http://127.0.0.1:9",
              "no_proxy": "", "NO_PROXY": ""}


@dataclass(frozen=True)
class Context:
    """What the cases need to know about this run."""

    stata: str
    python: str
    run_dir: Path
    source: str
    bare_python: str | None
    unsupported_python: str | None
    reference: str | None
    live: bool
    token: str
    old_python: str | None = None

    @property
    def source_is_web(self) -> bool:
        return self.source.startswith(("http://", "https://"))


@dataclass(frozen=True)
class Session:
    """One fresh Stata session that runs one scenario of a test do-file.

    ``python`` names the interpreter the session selects: ``tested``, ``bare``,
    ``unsupported``, ``old``, ``private`` (the session's private Python path),
    ``default`` (no choice: Stata's own setting), or ``none`` (Stata is started
    with an emptied PATH, so it finds no Python at all). ``expect_failure`` is
    the failure label that must appear in the log when the session is meant to
    fail.

    ``home`` is the session's ``STDATA360_HOME``, relative to the case folder;
    empty means ``<session>/home``. ``private`` asks the runner to build a
    stand-in private Python there first: ``ready`` (complete), ``unready``
    (no ready file), ``ready-no-exec`` (no ``bin/python``), ``child`` (guarded
    client), or ``deferred`` (guard enabled only after live requests).
    ``environment`` adds settings to the session's environment.
    """

    name: str
    do_file: str
    scenario: str
    python: str = "tested"
    source: str | None = None
    values: dict[str, str] = field(default_factory=dict)
    expect_failure: str = ""
    home: str = ""
    private: str = ""
    environment: dict[str, str] = field(default_factory=dict)


@dataclass(frozen=True)
class Outcome:
    """Result of one session or one other check inside a case."""

    name: str
    passed: bool
    detail: str


CaseFunction = Callable[[Context], list[Outcome]]
CASES: dict[str, CaseFunction] = {}
LIVE_CASES: set[str] = set()


def case(name: str, *, live: bool = False) -> Callable[[CaseFunction], CaseFunction]:
    """Register a case under ``name``. Live cases run only with ``--live``."""

    def register(function: CaseFunction) -> CaseFunction:
        CASES[name] = function
        if live:
            LIVE_CASES.add(name)
        return function

    return register


def say(text: str = "") -> None:
    sys.stdout.write(text + "\n")
    sys.stdout.flush()


# ---- Stata sessions ---------------------------------------------------------

def stata_quote(value: str) -> str:
    """Wrap a value in Stata compound quotes, which may hold spaces and quotes."""
    return "`\"" + value + "\"'"


def session_environment(home: Path, extra: dict[str, str] | None = None) -> dict[str, str]:
    """The environment of a Stata session: STDATA360_HOME always in the run folder.

    Settings that the setup script reads are removed, so the user's own
    environment cannot change a case; a case sets them through ``extra``.
    """
    environment = dict(os.environ, PYTHONDONTWRITEBYTECODE="1", STDATA360_HOME=str(home))
    for name in ("STDATA360_SETUP_PATH", "STANDIN_MODE"):
        environment.pop(name, None)
    environment.update(extra or {})
    return environment


def check_home(home: Path, run_dir: Path) -> None:
    """Refuse a STDATA360_HOME outside the run folder or inside the real one (R12)."""
    resolved = home.resolve()
    if run_dir not in resolved.parents:
        raise ValueError(f"STDATA360_HOME must be inside the run folder: {home}")
    real = REAL_HOME.resolve()
    if resolved == real or real in resolved.parents:
        raise ValueError(f"STDATA360_HOME must not be the real private Python folder: {home}")


def run_stata(ctx: Context, folder: Path, do_name: str, *, empty_path: bool = False,
              home: Path | None = None, extra: dict[str, str] | None = None) -> str:
    """Run one do-file in batch mode with ``folder`` as working folder; return the log."""
    home = home or folder / "home"
    check_home(home, ctx.run_dir)
    environment = session_environment(home, extra)
    if empty_path:
        environment["PATH"] = ""
    log = folder / (Path(do_name).stem + ".log")
    try:
        subprocess.run(
            [ctx.stata, "-b", "do", do_name], cwd=folder, env=environment,
            timeout=SESSION_TIMEOUT, check=False, stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
    except subprocess.TimeoutExpired:
        return f"Stata did not finish within {SESSION_TIMEOUT} seconds."
    except OSError as error:
        return f"Stata could not be started: {error}"
    if not log.is_file():
        return "Stata wrote no log."
    return log.read_text(encoding="utf-8", errors="replace")


def run_window(ctx: Context, folder: Path, home: Path) -> str:
    """Use a new background window. Only our unique do-file identifies it."""
    import signal

    app = Path(ctx.stata).parents[2]
    launch = folder / f"window_{ctx.token}.do"
    launch.write_text(f'version 16\ncd {stata_quote(str(folder))}\n'
                      'log using session.log, text replace\ncapture noisily do session.do\n'
                      'display "Window result " _rc\nlog close\nexit, clear STATA\n')
    def processes():
        lines = subprocess.check_output(["ps", "-axo", "pid=,command="], text=True).splitlines()
        return {int(pid): cmd for pid, cmd in (line.split(None, 1) for line in lines)
                if cmd.startswith(str(app / "Contents/MacOS/StataMP"))}

    before = processes()
    say(f"Stata windows before: {sorted(before)}")
    command = ["open", "-g", "-n", "-W", "-a", str(app), "--env", f"STDATA360_HOME={home}",
               "--env", "PYTHONDONTWRITEBYTECODE=1", "--args", "do", str(launch)]
    try:
        subprocess.run(command, cwd=folder, stdin=subprocess.DEVNULL, timeout=75, check=True)
    except (OSError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        say(f"Window did not finish normally: {error}")
    finally:
        for sig in (signal.SIGTERM, signal.SIGKILL):
            own = [pid for pid, cmd in processes().items()
                   if pid not in before and cmd.endswith(f" do {launch}")]
            if not own:
                break
            for pid in own:
                try:
                    os.kill(pid, sig)
                except ProcessLookupError:
                    pass
            time.sleep(1)
        say(f"Stata windows after: {sorted(processes())}")
    log = folder / "session.log"
    return log.read_text(errors="replace") if log.exists() else "No window log."


def run_terminal(ctx: Context, folder: Path, home: Path, scenario: str) -> str:
    """Interrupt a foreground request, then retry in the same terminal."""
    import pty
    import select
    import signal

    env = session_environment(home, {"TERM": "dumb"})
    pid, fd = pty.fork()
    if pid == 0:
        os.chdir(folder)
        os.execve(ctx.stata, [ctx.stata, "-q"], env)
    output = bytearray()
    started = folder / "download.pid"
    child = None

    def wait_until(done, seconds=60):
        deadline = time.monotonic() + seconds
        while not done():
            if time.monotonic() >= deadline:
                raise TimeoutError("Terminal Stata timed out")
            if select.select([fd], [], [], 0.1)[0]:
                block = os.read(fd, 65536)
                if not block:
                    raise OSError("Stata closed the terminal")
                output.extend(block)

    def stopped():
        try:
            os.kill(child, 0)
        except ProcessLookupError:
            return True
        return False

    try:
        wait_until(lambda: output.endswith(b". "))
        os.write(fd, b"quietly do session.do\n")
        wait_until(lambda: (folder / "next.txt").is_file() and output.endswith(b". "))
        if scenario == "dialog_interrupt":
            os.write(fd, b"capture noisily stdata360 dialog_fill, agency(A) dataflow(F)\n")
        elif scenario == "choose_interrupt":
            os.write(fd, b"capture noisily stdata360 choose, agency(A) dataflow(F)\n")
        elif scenario == "list_interrupt":
            os.write(fd, b"capture noisily stdata360 describe, agency(A) dataflow(F) frame(interrupted)\n")
        else:
            os.write(fd, b"capture noisily stdata360 get, agency(WB.DEC) dataflow(DF_WDI_POPULATION) "
                         b"key(KEN.POP._T._T._T.PS.A) start(2015) frame(interrupted)\n")
        wait_until(lambda: started.exists() and started.stat().st_size)
        child = int(started.read_text(encoding="ascii"))
        os.write(fd, b"\x03")
        wait_until(lambda: b"^C" in output and output.endswith(b". ") and stopped(), 15)
        os.write(fd, b"pilot_resume `=_rc'\n")
        wait_until(lambda: b"Break returned" in output and output.endswith(b". "))
        os.write(fd, b"exit, clear\n")
        # Drain the terminal while Stata closes it. EOF is normal here.
        deadline = time.monotonic() + 15
        while time.monotonic() < deadline and select.select([fd], [], [], 1)[0]:
            block = os.read(fd, 65536)
            if not block:
                break
            output.extend(block)
    except OSError as error:
        output.extend(str(error).encode())
    finally:
        (folder / "session.log").write_bytes(output)
        os.close(fd)
        if not os.waitpid(pid, os.WNOHANG)[0]:
            try:
                os.kill(pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            os.waitpid(pid, 0)
    return output.decode(errors="replace")


def run_hosted(ctx: Context, folder: Path, home: Path) -> str:
    """Start Stata inside Python before poisoning the separate program's environment."""
    utilities = next(parent / "utilities" for parent in Path(ctx.stata).parents
                     if (parent / "utilities/pystata").is_dir())
    code = """
import os, sys
sys.path.insert(0, sys.argv[1])
from pystata import config
config.init(sys.argv[2], splash=False)
from pystata import stata
os.environ["PYTHONHOME"] = os.environ["PYTHONPATH"] = "/nonexistent"
stata.run("do session.do")
"""
    log = folder / "session.log"
    edition = Path(ctx.stata).name.split("-")[-1]
    with log.open("w", encoding="utf-8") as stream:
        subprocess.run([ctx.python, "-B", "-c", code, str(utilities), edition],
                       cwd=folder, env=session_environment(home), timeout=SESSION_TIMEOUT,
                       stdin=subprocess.DEVNULL, stdout=stream, stderr=subprocess.STDOUT)
    return log.read_text(encoding="utf-8", errors="replace")


def session_python(ctx: Context, session: Session, home: Path) -> str | None:
    """Return the interpreter path a session selects, or None for ``none`` and ``default``."""
    paths = {"tested": ctx.python, "bare": ctx.bare_python,
             "unsupported": ctx.unsupported_python, "old": ctx.old_python, "none": None, "default": None,
             "private": str(home / "python" / "bin" / "python")}
    if session.python not in paths:
        raise ValueError(f"Unknown session Python: {session.python}")
    if session.python in ("bare", "unsupported") and not paths[session.python]:
        raise ValueError(f"Session {session.name} needs --{session.python}-python")
    return paths[session.python]


def session_home(ctx: Context, case_name: str, session: Session) -> Path:
    case_folder = ctx.run_dir / case_name
    return case_folder / (session.home or f"{session.name}/home")


def tested_environment(ctx: Context) -> Path:
    """The folder of the tested Python's virtual environment (holds pyvenv.cfg)."""
    environment = Path(ctx.python).parent.parent
    if not (environment / "pyvenv.cfg").is_file():
        raise ValueError(f"--python must be the python of a virtual environment: {ctx.python}")
    return environment


def build_private_python(ctx: Context, home: Path, *, ready: bool) -> Path:
    """Build a stand-in private Python in ``home`` without any download (review P3).

    ``<home>/python`` is a real folder in the run folder holding a link to the
    tested Python, a copy of its environment's ``pyvenv.cfg``, a link to its
    ``lib`` folder and, if ``ready``, its own ready file. Removing the folder
    removes only the links, so the tested environment is never changed.
    """
    check_home(home, ctx.run_dir)
    source = tested_environment(ctx)
    private = home / "python"
    (private / "bin").mkdir(parents=True)
    (private / "bin" / "python").symlink_to(ctx.python)
    shutil.copyfile(source / "pyvenv.cfg", private / "pyvenv.cfg")
    (private / "lib").symlink_to(source / "lib", target_is_directory=True)
    if ready:
        (private / READY_FILE).write_text(
            "pyxcore_version=0.9.0\n"
            "pyxcore_url=https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip\n"
            f"pyxcore_constraints={CONSTRAINTS}\n", encoding="utf-8")
    return private


def install_child(ctx: Context, private: Path, folder: Path) -> None:
    """Intercept only this throwaway interpreter, preserving the launch flags."""
    program = private / "bin/python"
    program.unlink()
    program.write_text(
        "#!/bin/sh\n"
        'test "$1 $2 $3 $4 $5" = "-E -P -B -X utf8" || exit 2\n'
        'shift 5\n'
        f'exec {shlex.quote(ctx.python)} -E -P -B -X utf8 '
        f'{shlex.quote(str(TESTS / "pilot_child.py"))} "$@"\n', encoding="utf-8")
    program.chmod(0o755)
    for name in ("expected.txt", "calls.jsonl"):
        (folder / name).touch(exist_ok=False)


def check_listing_call(call: dict) -> str:
    """A ticket names the operation, response, optional agency or column, and all flag."""
    mode, scenario, *options = call["scenario"].split(":")
    option = options[0] if options else ""
    endpoint = "https://idpms-qa.worldbank.org/disseminate/sdmx"
    fields = ["endpoint", endpoint, "agency"]
    if mode == "datasets":
        fields.append(option)
        expected = [["get_dataflows", [option] if option else [], {}]]
    else:
        fields += ["A", "dataflow", "F", "column", option, "all", "1" if options[1:] else ""]
        expected = [["get_schema", ["A", "F"], {}]]
        if scenario not in ("missing_flow", "wrong_flow", "no_codes", "unknown_column"):
            expected.append(["get_availability", ["A", "F"], {}])
    if scenario == "untested":
        expected = []
    factory = [[[endpoint], {}]] if expected else []
    if (call["mode"] != mode or call.get("options") != fields + [""] or
            call["factory"] != factory or call["requests"] != expected or
            call["closed"] != len(factory)):
        return f"Expected {fields} and {expected}, recorded {call}"
    return ""


def check_calls(folder: Path) -> str:
    """Require one fresh record for every expected launch, including errors."""
    expected = (folder / "expected.txt").read_text().splitlines()
    calls = [json.loads(line) for line in (folder / "calls.jsonl").read_text().splitlines()]
    if [call.get("scenario") for call in calls] != expected or (folder / "next.txt").exists():
        return f"Expected {expected}, recorded {[c.get('scenario') for c in calls]}"
    for call in calls:
        scenario = call["scenario"]
        if call["network"] or call["real"]:
            return f"Unexpected call: {call}"
        if scenario in ("interrupt", "describe:interrupt", "choose:interrupt", "dialog:interrupt"):
            if not call.get("interrupted"):
                return "The stand-in did not receive the interrupt"
        elif not call.get("complete") and scenario not in ("value_error", "key_error"):
            return f"Child failed: {call}"
        if scenario.startswith(("choose:", "download:")):
            mode = "get" if scenario.startswith("download:") else "choose"
            count = int(scenario != "choose:untested")
            methods = [name for name, args, options in call["requests"]]
            allowed = [["get_data"]] if mode == "get" else [
                ["get_schema"] + ["get_availability"] * n for n in range(3)]
            if (call["mode"] != mode or methods not in (allowed if count else [[]])
                    or len(call["factory"]) != count or call["closed"] != count):
                return f"Unexpected guided request: {call}"
            continue
        if scenario.startswith("dialog:"):
            count = int(scenario != "dialog:untested")
            if scenario == "dialog:interrupt":
                continue
            if (call["mode"] not in ("choose", "get") or len(call["factory"]) != count
                    or call["closed"] != count):
                return f"Unexpected dialog request: {call}"
            continue
        if scenario.startswith(("datasets:", "describe:")):
            problem = check_listing_call(call)
            if problem:
                return problem
            continue
        mode = "check" if scenario in ("check", "unknown", "commit", "archive",
                                      "tested_commit", "untested") else "get"
        count = int(mode == "get" and scenario not in ("get_untested", "bad_filters"))
        if call["mode"] != mode:
            return f"Unexpected call: {call}"
        for method, _, options in call["requests"]:
            if method != "get_data" or (options["key"] is None) == (options["filters"] is None):
                return f"Expected get_data with exactly one of key or filters: {call}"
        if (len(call["factory"]), len(call["requests"]), call["closed"]) != (count,) * 3:
            return f"Unexpected client, request or close count: {call}"
    return ""


def small_python_runtime(python: str, folder: Path) -> Path:
    """Copy the interpreter and only the standard modules these checks use."""
    probe = """\
import compileall, dataclasses, decimal, encodings.ascii, importlib.metadata, json
import pathlib, platform, shutil, signal, sys, sysconfig, traceback, unicodedata, zlib
importlib.metadata.version("py-xcore")
platform.machine()
sysconfig.get_paths()
base = pathlib.Path(sys.base_prefix).resolve()
files = [pathlib.Path(m.__file__) for m in tuple(sys.modules.values())
         if getattr(m, '__file__', None)]
print(json.dumps([str(base), str(pathlib.Path(sys._base_executable).resolve().relative_to(base)),
                  sorted({str(p.relative_to(base)) for p in files
                          if p.is_relative_to(base) and p.is_file()})]))
"""
    base, executable, files = json.loads(subprocess.check_output(
        [python, "-I", "-B", "-c", probe], stdin=subprocess.DEVNULL, text=True))
    root = Path(base)
    (folder / "lib" / f"python{sys.version_info.major}.{sys.version_info.minor}" /
     "lib-dynload").mkdir(parents=True, exist_ok=True)
    files.extend(str(path.relative_to(root)) for path in (root / "lib").glob("*.dylib"))
    for name in [executable, *files]:
        target = folder / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(root / name, target)
    return Path(executable)


def write_standin_uv(ctx: Context, folder: Path, *, small: bool = False) -> Path:
    """Write a stand-in uv for the setup cases; return its folder.

    ``venv --help`` mentions ``--managed-python``; ``venv <env>`` builds the
    stand-in private Python with its own copies of both library folders;
    ``pip install`` does nothing. With ``STANDIN_MODE=verify_fail``
    the Python it builds cannot answer, so the script's verification fails;
    with ``STANDIN_MODE=pip_fail`` the install step fails.
    Each call is recorded in ``uv-calls.log`` next to the program.
    """
    libraries = tested_environment(ctx) / "lib"
    if small:
        base = folder / "small-base"
        executable = small_python_runtime(ctx.python, base)
        libraries = folder / "small-lib"
        site = libraries / "python3.13" / "site-packages"
        for name in ("py_xcore/__init__.py", "pandas/__init__.py", "pandas/io/__init__.py",
                     "pandas/io/stata.py", "pysdmx/__init__.py", "pysdmx/model.py"):
            module = site / name
            module.parent.mkdir(parents=True, exist_ok=True)
            module.touch()
        info = site / "py_xcore-0.9.0.dist-info"
        info.mkdir()
        (info / "METADATA").write_text("Name: py-xcore\nVersion: 0.9.0\n")
        (info / "direct_url.json").write_text(json.dumps({
            "url": "https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip",
            "archive_info": {},
        }))
    else:
        base = Path(subprocess.check_output(
            [ctx.python, "-I", "-B", "-c", "import sys; print(sys.base_prefix)"],
            text=True, stdin=subprocess.DEVNULL).strip()).resolve()
        executable = Path(ctx.python).resolve().relative_to(base)
    bin_folder = folder / "bin"
    bin_folder.mkdir(parents=True)
    calls = shlex.quote(str(bin_folder / "uv-calls.log"))
    lines = [
        "#!/bin/sh",
        "# Stand-in uv, written by tests/run_pilot_checks.py.",
        f"printf 'uv %s\\n' \"$*\" >> {calls}",
        'case "$1" in',
        '    --version) echo "uv 0.0.0 (stand-in)" ;;',
        "    venv)",
        '        if [ "${2:-}" = "--help" ]; then echo "      --managed-python"; exit 0; fi',
        '        for last in "$@"; do :; done',
        '        mkdir -p "$last/bin"',
        '        if [ "${STANDIN_MODE:-}" = "verify_fail" ]; then',
        "            printf '#!/bin/sh\\nexit 1\\n' > \"$last/bin/python\"",
        '            chmod +x "$last/bin/python"',
        "            exit 0",
        "        fi",
        f'        cp -cR {shlex.quote(str(base))} "$last/base" || exit 1',
        f'        cp -cR {shlex.quote(str(libraries))} "$last/lib" || exit 1',
        f'        ln -s {shlex.quote(f"../base/{executable}")} "$last/bin/python" || exit 1',
        '        printf "home = %s\\ninclude-system-site-packages = false\\n" "$last/base/bin" > "$last/pyvenv.cfg" || exit 1',
        '        case "${STANDIN_MODE:-}" in',
        '            compile_fail)',
        '                cache="$last/lib/python3.13/site-packages/py_xcore/__pycache__"',
        '                mkdir -p "$cache"',
        '                rm -f "$cache/__init__.cpython-313.pyc"',
        '                mkdir "$cache/__init__.cpython-313.pyc" || exit 1 ;;',
        '            compile_outside)',
        '                outside="${last%/*}-outside"',
        '                mv "$last/lib" "$outside" && ln -s "$outside" "$last/lib" || exit 1 ;;',
        '            compile_stop)',
        '                mv "$last/bin/python" "$last/bin/real-python" || exit 1',
        '                cat > "$last/bin/python" <<\'PYTHON\'',
        '#!/bin/sh',
        'if [ "${5:-}" = "-" ] && [ "${8:-}" = run ] && [ ! -f "${0%/*}/pilot-stopped" ]; then',
        '    : > "${0%/*}/pilot-stopped"',
        '    kill -TERM "$PPID"',
        '    exit 143',
        'fi',
        'exec "${0%/*}/real-python" "$@"',
        'PYTHON',
        '                chmod +x "$last/bin/python" || exit 1 ;;',
        '        esac',
        "        ;;",
        '    pip) if [ "${STANDIN_MODE:-}" = "pip_fail" ] && [ "${2:-}" = "install" ]; then exit 1; fi ;;',
        "esac",
        "exit 0",
    ]
    program = bin_folder / "uv"
    program.write_text("\n".join(lines) + "\n", encoding="utf-8")
    program.chmod(0o755)
    return bin_folder


def tested_python_intact(ctx: Context, expected: dict[str, str]) -> Outcome | None:
    """After a case: the tested Python and all its libraries must still be in place."""
    if not expected:
        return None
    found = python_packages(ctx.python)
    passed = Path(ctx.python).exists() and found == expected
    return Outcome("tested-python-intact", passed,
                   f"tested Python present with py-xcore {found.get('py-xcore', '?')}"
                   + ("" if found == expected else f"; libraries differ: {found}"))


def write_wrapper(ctx: Context, session: Session, folder: Path, home: Path) -> Path:
    """Write the do-file that sets session-only paths and runs the test do-file."""
    plus = folder / "plus"
    plus.mkdir()
    values = {
        "scenario": session.scenario,
        "tests": str(TESTS),
        "repository": str(REPOSITORY),
        "source": session.source or ctx.source,
        "source_is_folder": "0" if ctx.source_is_web else "1",
        "plus": str(plus),
        "work": str(folder),
        "marker": str(folder / "marker.txt"),
        "token": ctx.token,
        "tested_python": ctx.python,
        "home": str(home),
        "run_dir": str(ctx.run_dir),
        **session.values,
    }
    lines = [
        "// Written by tests/run_pilot_checks.py for one pilot session.",
        "// The two settings below last for this Stata session only.",
        "version 16",
        f"sysdir set PLUS {stata_quote(str(plus))}",
    ]
    interpreter = session_python(ctx, session, home)
    if interpreter:
        lines.append(f"python set exec {stata_quote(interpreter)}")
    lines += [f"local pilot_{key} {stata_quote(value)}" for key, value in values.items()]
    lines.append(f"include {stata_quote(str(TESTS / session.do_file))}")
    wrapper = folder / "session.do"
    wrapper.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return wrapper


def log_tail(log: str, lines: int) -> str:
    return "\n".join("    | " + line for line in log.splitlines()[-lines:])


def run_session(ctx: Context, case_name: str, session: Session) -> Outcome:
    """Run one session and judge it by its pass marker."""
    folder = ctx.run_dir / case_name / session.name
    folder.mkdir(parents=True)
    name = f"{case_name}/{session.name}"
    home = session_home(ctx, case_name, session)
    try:
        check_home(home, ctx.run_dir)
        if session.private and not (home / "python").exists():
            private = build_private_python(ctx, home,
                                           ready=session.private not in ("unready", "deferred"))
            if session.private in ("child", "deferred"):
                install_child(ctx, private, folder)
            if session.private == "ready-no-exec":
                (private / "bin" / "python").unlink()
        wrapper = write_wrapper(ctx, session, folder, home)
    except (OSError, ValueError) as error:
        say(f"[{name}] FAILURE: {error}")
        return Outcome(name, False, str(error))
    started = time.monotonic()
    if session.scenario in ("interrupt", "list_interrupt", "choose_interrupt", "dialog_interrupt"):
        log = run_terminal(ctx, folder, home, session.scenario)
    elif case_name == "dialog-window":
        log = run_window(ctx, folder, home)
    elif case_name == "hosted":
        log = run_hosted(ctx, folder, home)
    else:
        log = run_stata(ctx, folder, wrapper.name, empty_path=session.python == "none",
                        home=home, extra=session.environment)
    seconds = time.monotonic() - started
    marker = folder / "marker.txt"
    expected_marker = f"PASS {ctx.token} {session.scenario}"
    marked = marker.is_file() and marker.read_text(encoding="utf-8").strip() == expected_marker
    verdict = "PASS" if marked else "FAILURE"

    if session.expect_failure:
        label = f"{FAILURE_LABEL} {session.expect_failure}"
        passed = verdict == "FAILURE" and label in log
        detail = (f"reported as {verdict}; a FAILURE with the label "
                  f"'{session.expect_failure}' was expected")
    else:
        passed = verdict == "PASS"
        detail = f"reported as {verdict}"
    if session.private in ("child", "deferred"):
        problem = check_calls(folder)
        if problem:
            passed, detail = False, problem
    say(f"[{name}] {detail} -> {'ok' if passed else 'NOT ok'} ({seconds:.0f} s)")
    say(f"    log: {folder / 'session.log'}")
    say(log_tail(log, 6 if passed else 30))
    return Outcome(name, passed, detail)


def run_sessions(ctx: Context, case_name: str, sessions: list[Session]) -> list[Outcome]:
    return [run_session(ctx, case_name, session) for session in sessions]


# ---- Environment record -----------------------------------------------------

def record_environment(ctx: Context, name: str) -> dict[str, str]:
    """Start a plain Stata session and record what it reports about itself."""
    folder = ctx.run_dir / name
    folder.mkdir()
    lines = ["version 16", "tempname out",
             'file open `out\' using "environment.txt", write text replace']
    lines += [f"file write `out' `\"{key}=`c({key})'\"' _n" for key in ENVIRONMENT_KEYS]
    lines.append("file close `out'")
    (folder / "environment.do").write_text("\n".join(lines) + "\n", encoding="utf-8")
    log = run_stata(ctx, folder, "environment.do", home=folder / "home")
    record: dict[str, str] = {}
    output = folder / "environment.txt"
    if output.is_file():
        for line in output.read_text(encoding="utf-8").splitlines():
            key, _, value = line.partition("=")
            record[key] = value
    profile = re.search(r"^running (.*profile\.do) \.\.\.", log, re.IGNORECASE | re.MULTILINE)
    record["profile_do_ran"] = "yes" if profile else "no"
    return record


def real_install_files(record: dict[str, str]) -> list[str]:
    """List stdata360 files in the user's real install and personal folders."""
    found: list[str] = []
    for key in ("sysdir_plus", "sysdir_personal"):
        # Stata's default folders may start with "~", which Python does not expand.
        folder = Path(record.get(key, "")).expanduser()
        if record.get(key) and folder.is_dir():
            for path in sorted(folder.rglob(f"{PACKAGE}*")):
                status = path.stat()
                found.append(f"{path} size={status.st_size} mtime={status.st_mtime_ns}")
    return found


def top_state(folder: Path, depth: int = 2) -> list[str]:
    """Names, sizes and times of the entries in the top ``depth`` levels of
    ``folder`` (links not followed). Enough to see that setup did not run there,
    without walking a full Python of tens of thousands of files, whose deeper
    folders the owner's own work may change during a run."""
    if not folder.exists():
        return []
    state = []
    level = [folder]
    for _ in range(depth):
        below = []
        for parent in level:
            if parent.is_symlink() or not parent.is_dir():
                continue
            for path in sorted(parent.iterdir()):
                status = path.lstat()
                state.append(f"{path.relative_to(folder)} {status.st_size} {status.st_mtime_ns}")
                below.append(path)
        level = below
    return state


def tree_state(folder: Path) -> list[str]:
    """Names, sizes and times of everything below ``folder`` (links not followed)."""
    if not folder.exists():
        return []
    state = []
    for path in sorted(folder.rglob("*")):
        status = path.lstat()
        state.append(f"{path.relative_to(folder)} {status.st_size} {status.st_mtime_ns}")
    return state


def python_packages(python: str | None) -> dict[str, str]:
    """Versions of DEPENDENCIES in the tested Python, read without importing them."""
    if not python:
        return {}
    code = "\n".join([
        "import importlib.metadata as metadata, json, sys",
        "found = {}",
        "for name in sys.argv[1:]:",
        "    try:",
        "        found[name] = metadata.version(name)",
        "    except metadata.PackageNotFoundError:",
        "        found[name] = 'not installed'",
        "print(json.dumps(found))",
    ])
    try:
        result = subprocess.run([python, "-B", "-I", "-c", code, *DEPENDENCIES], capture_output=True,
                                text=True, timeout=60, check=False, stdin=subprocess.DEVNULL)
        if result.returncode != 0:
            return {"error": result.stderr.strip()[-300:]}
        return json.loads(result.stdout)
    except (OSError, subprocess.TimeoutExpired, json.JSONDecodeError) as error:
        return {"error": str(error)}


# ---- Install sources --------------------------------------------------------

def manifest_files(manifest: str) -> list[str]:
    """Return the file names a package manifest installs (its ``f`` lines)."""
    return [line.split()[1] for line in manifest.splitlines() if re.match(r"f\s+\S", line)]


def read_source_file(source: str, name: str) -> bytes:
    if source.startswith(("http://", "https://")):
        with urllib.request.urlopen(f"{source.rstrip('/')}/{name}", timeout=60) as response:
            return response.read()
    return (Path(source) / name).read_bytes()


def copy_source(ctx: Context, target: Path) -> Path:
    """Copy the package's install files from the source into a new folder."""
    target.mkdir(parents=True)
    manifest = read_source_file(ctx.source, f"{PACKAGE}.pkg")
    names = ["stata.toc", f"{PACKAGE}.pkg", *manifest_files(manifest.decode("utf-8"))]
    for name in names:
        (target / name).write_bytes(read_source_file(ctx.source, name))
    return target


def offline_source(ctx: Context, folder: Path) -> str | None:
    """Install source for a session that blocks the network (``NO_NETWORK``).

    Stata's ``net install`` obeys the same proxy setting, so it cannot read a
    web address in such a session. When the source is a web address, the runner
    copies the same files from it into ``folder`` first, and the session
    installs from that copy. With a folder source, nothing changes (``None``).
    """
    if not ctx.source_is_web:
        return None
    return str(copy_source(ctx, folder / "source-offline"))


# ---- Cases ------------------------------------------------------------------

@case("install")
def install_case(ctx: Context) -> list[Outcome]:
    """Clean install, second install, changed source, uninstall, and two self-tests."""
    sources = ctx.run_dir / "install" / "sources"
    try:
        spaced = copy_source(ctx, sources / "source with spaces")
        changed = copy_source(ctx, sources / "changed")
        broken = copy_source(ctx, sources / "broken-manifest")
    except (OSError, ValueError) as error:
        say(f"[install] FAILURE: the install source cannot be read: {error}")
        return [Outcome("install/sources", False, f"install source cannot be read: {error}")]

    command = changed / f"{PACKAGE}.ado"
    command.write_text(command.read_text(encoding="utf-8") + "// changed copy\n", encoding="utf-8")
    manifest = broken / f"{PACKAGE}.pkg"
    kept = [line for line in manifest.read_text(encoding="utf-8").splitlines()
            if line.split()[1:2] != [HANDOFF]]
    manifest.write_text("\n".join(kept) + "\n", encoding="utf-8")

    return run_sessions(ctx, "install", [
        Session("main", "pilot_install.do", "install",
                values={"changed_source": str(changed)}),
        Session("source-with-spaces", "pilot_install.do", "install", source=str(spaced),
                values={"source_is_folder": "1"}),
        Session("broken-manifest", "pilot_install.do", "install", source=str(broken),
                values={"source_is_folder": "1"}, expect_failure="handoff_not_installed"),
        Session("fail-on-purpose", "pilot_install.do", "fail_on_purpose",
                expect_failure="deliberate_failure"),
    ])


@case("check")
def check_case(ctx: Context) -> list[Outcome]:
    """``stdata360 check`` in the tested environment."""
    proof = subprocess.run([ctx.python, "-B", str(TESTS / "pilot_child.py"), "--prove-guard"],
                           cwd=ctx.run_dir, capture_output=True, text=True, timeout=60)
    guard = Outcome("check/guard", proof.returncode == 0, (proof.stdout or proof.stderr).strip())
    return [guard] + run_sessions(ctx, "check", [
        Session("tested", "pilot_check.do", "tested", private="child"),
        Session("braces", "pilot_check.do", "tested", private="child",
                home="braces/h{bf:X}"),
        Session("launcher", "pilot_check.do", "tested", private="child",
                environment={"__PYVENV_LAUNCHER__": ctx.bare_python or "/usr/bin/python3",
                             "PYTHONEXECUTABLE": ctx.bare_python or "/usr/bin/python3"}),
        Session("python-first", "pilot_check.do", "python_first", private="child"),
        Session("source-warning", "pilot_check.do", "source_warning", private="child"),
    ])


@case("guidance")
def guidance_case(ctx: Context) -> list[Outcome]:
    """Each setup problem, in its own fresh session."""
    old = ctx.run_dir / "handoff-0.3.0.py"
    previous = subprocess.run(["git", "--no-lazy-fetch", "show", "96e6711:stdata360_handoff.py"],
                              cwd=REPOSITORY, capture_output=True)
    if previous.returncode or b'HANDOFF_VERSION = "0.3.0"' not in previous.stdout:
        return [Outcome("guidance/old-handoff", False, "Need local history at 96e6711")]
    old.write_bytes(previous.stdout)
    older = []
    if ctx.old_python:
        older.append(Session("old-python", "pilot_guidance.do", "unsupported_python",
                             python="old", values={"old_version": "1"}))
    else:
        say("[guidance/old-python] SKIPPED: supply --old-python below 3.11.")
    return run_sessions(ctx, "guidance", older + [
        *[Session(scenario, "pilot_boundary.do", scenario, private="child")
          for scenario in ("bad_text", "unsafe_path", "too_many", "wrong_width",
                           "numeric", "wrong_name", "wrong_float", "wrong_year", "log_text")],
        Session("no-python", "pilot_guidance.do", "no_python", python="none"),
        Session("unsupported-python", "pilot_guidance.do", "unsupported_python",
                python="unsupported"),
        Session("unsupported-python-started", "pilot_guidance.do",
                "unsupported_python_started", python="unsupported"),
        Session("pyxcore-missing", "pilot_guidance.do", "pyxcore_missing", python="bare"),
        Session("pyxcore-untested", "pilot_guidance.do", "pyxcore_untested", private="child",
                home="pyxcore-untested/h{bf:private}"),
        Session("handoff-mismatch", "pilot_guidance.do", "handoff_mismatch", private="child",
                values={"old": str(old)}),
        Session("handoff-missing", "pilot_guidance.do", "handoff_missing", private="child"),
    ])


@case("choose-offline")
def choose_offline_case(ctx: Context) -> list[Outcome]:
    """Exercise each screen in Stata, including failed requests and Break."""
    script = "pilot_choose_offline.do"
    return run_sessions(ctx, "choose-offline", [
        *[Session(name, script, name, private="child") for name in
          ("walk", "options", "lists", "limits80", "limits255", "empty", "errors", "broken")],
        Session("break", script, "choose_interrupt", private="child"),
        Session("no-python", script, "no_python", python="none"),
        Session("unsupported", script, "unsupported", python="unsupported"),
        Session("missing", script, "missing", python="bare"),
    ])


@case("dialog-offline")
def dialog_offline_case(ctx: Context) -> list[Outcome]:
    """Fill the same arrays without a window. Never contact the service."""
    return run_sessions(ctx, "dialog-offline", [
        Session("arrays", "pilot_dialog.do", "arrays", private="child"),
        Session("break", "pilot_dialog.do", "dialog_interrupt", private="child"),
        Session("no-python", "pilot_dialog.do", "no_python", python="none"),
        *([Session("unsupported", "pilot_dialog.do", "unsupported", python="unsupported")]
          if ctx.unsupported_python else []),
        *([Session("missing", "pilot_dialog.do", "missing", python="bare")] if ctx.bare_python else []),
    ])


@case("dialog-window")
def dialog_window_case(ctx: Context) -> list[Outcome]:
    """This case requires an explicit request and a Mac desktop."""
    if (sys.platform != "darwin" or not Path(ctx.stata).with_name("StataMP").is_file()
            or Path("/dev/console").stat().st_uid != os.getuid()):
        return [Outcome("dialog-window", False, "NOT RUN: no Stata window available.")]
    return run_sessions(ctx, "dialog-window", [
        Session("window", "pilot_dialog_window.do", "window", private="child"),
    ])


@case("list-offline")
def list_offline_case(ctx: Context) -> list[Outcome]:
    """Check the three listings, preflight errors, failed copies and Break."""
    script = "pilot_list_offline.do"
    return run_sessions(ctx, "list-offline", [
        Session("tables", script, "tables", private="child"),
        Session("errors", script, "errors", private="child"),
        Session("break", script, "list_interrupt", private="child"),
        Session("no-python", script, "no_python", python="none"),
        Session("unsupported", script, "unsupported", python="unsupported"),
        Session("missing", script, "missing", python="bare"),
    ])


@case("get-offline")
def get_offline_case(ctx: Context) -> list[Outcome]:
    """``stdata360 get`` with a stand-in client: no network in any session."""
    return run_sessions(ctx, "get-offline", [
        Session("main", "pilot_get_offline.do", "main", private="child"),
        Session("errors", "pilot_get_offline.do", "errors", private="child"),
    ])


@case("get-preserve")
def get_preserve_case(ctx: Context) -> list[Outcome]:
    """Repeat all failures with data in memory, then compare against references."""
    return run_sessions(ctx, "get-preserve", [
        Session("errors-data", "pilot_get_offline.do", "errors_data", private="child"),
        Session("compare", "pilot_get_offline.do", "compare", private="child"),
    ])


@case("setup-full-offline")
def setup_full_offline_case(ctx: Context) -> list[Outcome]:
    """Compile one full copy of both library trees, separate from the smaller cases."""
    case_name = "setup-full-offline"
    standin = write_standin_uv(ctx, ctx.run_dir / case_name)
    return run_sessions(ctx, case_name, [
        Session("main", "pilot_setup.do", "main",
                environment={"STDATA360_SETUP_PATH": f"{standin}:{SYSTEM_PATH}"},
                values={"uv_calls": str(standin / "uv-calls.log")}),
    ])


@case("setup-offline")
def setup_offline_case(ctx: Context) -> list[Outcome]:
    """``stdata360 setup`` from a ``net install`` copy, with a stand-in uv: no downloads.

    The stand-in uv is the only uv the setup script can find
    (``STDATA360_SETUP_PATH``). Where uv must be missing, a proxy that refuses
    connections makes the installer download fail at once, without the network.
    """
    folder = ctx.run_dir / "setup-offline"
    try:
        standin = write_standin_uv(ctx, folder, small=True)
        # A second stand-in, in a folder whose name has spaces, for the run
        # with spaces in every path (its uv calls are counted on their own).
        standin_spaces = write_standin_uv(ctx, folder / "stand-in with spaces", small=True)
        source_no_network = offline_source(ctx, folder)
    except (OSError, ValueError) as error:
        say(f"[setup-offline] FAILURE: {error}")
        return [Outcome("setup-offline/stand-in", False, str(error))]
    with_uv = {"STDATA360_SETUP_PATH": f"{standin}:{SYSTEM_PATH}"}
    with_uv_spaces = {"STDATA360_SETUP_PATH": f"{standin_spaces}:{SYSTEM_PATH}"}
    calls_spaces = {"uv_calls": str(standin_spaces / "uv-calls.log")}
    guards = {"system_path": SYSTEM_PATH, "standin": str(standin)}
    other = ctx.bare_python or "/usr/bin/python3"
    other_python = {"__PYVENV_LAUNCHER__": other, "PYTHONEXECUTABLE": other}
    return run_sessions(ctx, "setup-offline", [
        # The two Mac settings must not make setup rebuild a good private Python.
        Session("main-spaces", "pilot_setup.do", "main",
                environment={**with_uv_spaces, **other_python},
                values=calls_spaces, home="main spaces/home with spaces"),
        # Setup refuses folders it did not make, a second setup, another
        # system and a failed install, with the right message each time.
        Session("guards", "pilot_setup.do", "guards", environment=with_uv, values=guards),
        Session("python-started", "pilot_setup.do", "python_started", environment=with_uv),
        Session("uv-unavailable", "pilot_setup.do", "uv_unavailable",
                source=source_no_network,
                environment={"STDATA360_SETUP_PATH": SYSTEM_PATH, **NO_NETWORK}),
        Session("verify-fails", "pilot_setup.do", "verify_fails",
                environment={**with_uv, "STANDIN_MODE": "verify_fail"}),
        Session("unsafe-folder", "pilot_setup.do", "unsafe_folder", home="unsafe/home$folder",
                environment=with_uv),
        Session("messages", "pilot_setup.do", "messages"),
    ])


@case("setup-compile-offline")
def setup_compile_offline_case(ctx: Context) -> list[Outcome]:
    """Run the compile recovery checks separately so each case stays short."""
    case_name = "setup-compile-offline"
    standin = write_standin_uv(ctx, ctx.run_dir / case_name, small=True)
    return run_sessions(ctx, case_name, [
        Session(scenario, "pilot_setup.do", scenario,
                environment={"STDATA360_SETUP_PATH": f"{standin}:{SYSTEM_PATH}",
                             "STANDIN_MODE": scenario})
        for scenario in ("compile_fail", "compile_outside", "compile_stop")
    ])


@case("sessions")
def sessions_case(ctx: Context) -> list[Outcome]:
    """Private and manual choices leave Stata's own Python alone."""
    fake_home = ctx.run_dir / "sessions" / "default-home" / "fake home"
    return run_sessions(ctx, "sessions", [
        *[Session(scenario, "pilot_boundary.do", scenario, private="child")
          for scenario in ("unknown_key", "repeated_key", "ok_failure", "error_empty",
                           "bad_type", "bad_width", "bad_measure", "numeric_measure",
                           "repeated_measure", "unordered_measures", "missing_note",
                           "extra_note", "extra_column", "repeated_column")],
        Session("break", "pilot_break.do", "interrupt", private="child"),
        Session("private-used", "pilot_sessions.do", "private_used", python="unsupported",
                private="child"),
        Session("private-used-spaces", "pilot_sessions.do", "private_used", python="unsupported",
                private="child", home="private used spaces/home with spaces"),
        # STDATA360_HOME empty: the default folder under HOME, which ends in "/".
        Session("default-home", "pilot_sessions.do", "default_home", python="unsupported",
                private="child", home="default-home/fake home/.local/share/stdata360",
                environment={"STDATA360_HOME": "", "HOME": f"{fake_home}/"}),
        Session("no-exec", "pilot_sessions.do", "no_exec", python="unsupported",
                private="ready-no-exec"),
        Session("other-started", "pilot_sessions.do", "other_started", python="unsupported",
                private="child"),
        Session("no-private", "pilot_sessions.do", "no_private", python="unsupported"),
        Session("half-built", "pilot_sessions.do", "half_built", python="unsupported",
                private="unready"),
        Session("already-private", "pilot_sessions.do", "already_private", python="private",
                private="ready"),
        Session("no-python", "pilot_sessions.do", "no_python", python="none", private="child"),
        Session("nothing-permanent", "pilot_sessions.do", "nothing_permanent", python="default"),
        Session("failed-get", "pilot_sessions.do", "failed_get", python="unsupported",
                private="child"),
        Session("manual", "pilot_sessions.do", "manual"),
        Session("tilde", "pilot_sessions.do", "tilde", private="child",
                environment={"HOME": str(ctx.run_dir / "sessions" / "tilde")}),
    ])


@case("hosted")
def hosted_case(ctx: Context) -> list[Outcome]:
    """Run inside pystata without issuing python set exec."""
    return run_sessions(ctx, "hosted", [
        Session("pystata", "pilot_hosted.do", "hosted", python="default", private="child"),
    ])


def condition_applies(condition: str, built: tuple[int, ...]) -> bool | None:
    """Read one condition of the release list; None when its form is unknown.

    The list uses two forms: the Python version, and the system a line is for.
    """
    version = re.fullmatch(r"python_full_version\s*(<|>=)\s*'(\d+)\.(\d+)'", condition.strip())
    if version:
        return (built < (int(version[2]), int(version[3]))) == (version[1] == "<")
    system = re.fullmatch(r"sys_platform\s*==\s*'(\w+)'", condition.strip())
    return system[1] == sys.platform if system else None


def check_installed_versions(home: Path) -> Outcome:
    """Check every library in the live setup against the release list."""
    label = "setup-live/versions"
    try:
        with urllib.request.urlopen(CONSTRAINTS, timeout=60) as response:
            constraints = response.read().decode("utf-8")
    except (OSError, ValueError) as error:
        return Outcome(label, False, str(error))

    def normalize(name: str) -> str:
        return re.sub(r"[-_.]+", "-", name.lower())

    # Read the built environment's version, which may differ from the runner's.
    sites = list((home / "python/lib").glob("python*/site-packages"))
    if len(sites) != 1:
        return Outcome(label, False, f"Expected one Python library folder, found {len(sites)}")
    site = sites[0]
    python = re.fullmatch(r"python(\d+)\.(\d+)", site.parent.name)
    if not python:
        return Outcome(label, False, f"Unknown Python version in {site}")
    built = tuple(map(int, python.groups()))
    pins = {"py-xcore": "0.9.0"}
    for line in constraints.splitlines():
        requirement, separator, condition = line.partition("#")[0].partition(";")
        applies = [condition_applies(part, built) for part in condition.split(" or ")] if separator else [True]
        if None in applies:
            return Outcome(label, False, f"Unsupported constraints condition: {line}")
        if not any(applies):
            continue
        pin = re.fullmatch(r"([\w.-]+)==(\S+)", requirement.strip())
        if pin:
            pins[normalize(pin[1])] = pin[2]
    installed = {normalize(d.name): d.version for d in distributions(path=[str(site)])}
    differences = [f"{name} {version} (expected {pins.get(name, 'unlisted')})"
                   for name, version in installed.items() if pins.get(name) != version]
    if "py-xcore" not in installed or len(installed) < 2:
        differences.append("missing py-xcore or its libraries")
    return Outcome(label, not differences, ", ".join(differences) or f"{len(installed)} versions match")


@case("setup-live", live=True)
def setup_live_case(ctx: Context) -> list[Outcome]:
    """The real setup: real uv (or its installer), real downloads into the run folder.

    Then, in new sessions with the same folder: check and the Kenya get without
    python set exec, and a second setup that reports "already set up".
    """
    home = "home"
    profiles = [Path.home() / name for name in
                (".zshrc", ".zprofile", ".bashrc", ".bash_profile", ".profile")]

    def profile_state() -> list[str]:
        return [f"{path} {path.stat().st_size} {path.stat().st_mtime_ns}"
                for path in profiles if path.is_file()]

    profiles_before = profile_state()
    outcomes = run_sessions(ctx, "setup-live", [
        Session("setup", "pilot_setup_live.do", "setup", python="default", home=home),
        Session("use", "pilot_setup_live.do", "use", python="default", home=home),
        Session("again", "pilot_setup_live.do", "again", python="default", home=home),
        # No uv can be found: setup installs its own with uv's installer.
        Session("installer", "pilot_setup_live.do", "setup", python="default",
                home="home-installer", environment={"STDATA360_SETUP_PATH": SYSTEM_PATH},
                values={"expect_uv": "installed"}),
    ])
    folder = ctx.run_dir / "setup-live" / home
    outcomes.append(check_installed_versions(folder))
    size = sum(path.lstat().st_size for path in folder.rglob("*")) if folder.is_dir() else 0
    say(f"[setup-live] the private Python folder holds {size / 1e6:.0f} MB: {folder}")
    outcomes.append(Outcome("setup-live/size", 0 < size < 1e9,
                            f"{size / 1e6:.0f} MB in {folder}"))
    outcomes.append(Outcome("setup-live/profiles-unchanged", profile_state() == profiles_before,
                            "the user's shell profile files have the same size and time"))
    return outcomes


@case("choose-live", live=True)
def choose_live_case(ctx: Context) -> list[Outcome]:
    """Compare every click with a fresh query and each download with the last screen."""
    from pilot_choose_reference import PATHS, ServiceChange

    folder = ctx.run_dir / "choose-live" / "reference"
    folder.mkdir(parents=True)
    outcomes = []
    for name, (_, flow, _) in PATHS.items():
        log = folder / (name + ".log")
        with log.open("w", encoding="utf-8") as stream:
            result = subprocess.run([ctx.python, "-B", str(TESTS / "pilot_choose_reference.py"), name],
                                    cwd=folder, stdin=subprocess.DEVNULL, stdout=stream,
                                    stderr=subprocess.STDOUT, timeout=SESSION_TIMEOUT)
        reference = f"choose-live/reference/{name}"
        say(f"[{reference}] log: {log}")
        say(log.read_text(encoding="utf-8"))
        outcomes.append(Outcome(reference, result.returncode == 0, str(log)))
        if result.returncode == ServiceChange.exit_code:
            # Fail this path but still check the other datasets.
            continue
        if result.returncode:
            break
        outcomes.append(run_session(ctx, "choose-live", Session(
            name, "pilot_choose_live.do", flow, values={"reference": str(folder / (name + ".json"))})))
        if not outcomes[-1].passed:
            break
    return outcomes


@case("list-live", live=True)
def list_live_case(ctx: Context) -> list[Outcome]:
    """Make the comparison tables with the same Python in a separate process."""
    folder = ctx.run_dir / "list-live" / "reference"
    folder.mkdir(parents=True)
    log = folder / "reference.log"
    with log.open("w", encoding="utf-8") as stream:
        result = subprocess.run([ctx.python, "-B", str(TESTS / "pilot_list_reference.py")],
                                cwd=folder, stdin=subprocess.DEVNULL, stdout=stream,
                                stderr=subprocess.STDOUT, timeout=SESSION_TIMEOUT)
    say(f"[list-live/reference] log: {log}")
    say(log.read_text(encoding="utf-8"))
    reference = Outcome("list-live/reference", result.returncode == 0, str(log))
    if not reference.passed:
        return [reference]
    return [reference, run_session(ctx, "list-live", Session(
        "tables", "pilot_list_live.do", "live", values={"reference": str(folder)}))]


@case("get-live", live=True)
def get_live_case(ctx: Context) -> list[Outcome]:
    """Check Kenya and rice against recent references, refusals and an empty request.

    Make the reference first with the tested Python, in a new folder of its
    own outside the repository and outside the run folder (the run folder must
    be new or empty):
    ``<tested python> tests/data360_reference.py --pilot <reference folder>/reference.csv``
    """
    if not ctx.reference:
        say("[get-live] FAILURE: a live run needs --reference <reference folder>/reference.csv, "
            "made in the same hour in a folder outside the run folder.")
        return [Outcome("get-live", False, "needs --reference")]
    return run_sessions(ctx, "get-live", [
        Session("kenya", "pilot_get_live.do", "live", private="deferred",
                values={"reference": ctx.reference}),
    ])


@case("regression")
def regression_case(ctx: Context) -> list[Outcome]:
    """Keep the batch log in the run folder. The do-file changes to the repository."""
    folder = ctx.run_dir / "regression"
    folder.mkdir()
    outcomes: list[Outcome] = []

    stem = f"{PACKAGE}_pilot_regression_{ctx.token}"
    wrapper = folder / f"{stem}.do"
    marker = folder / "marker.txt"
    wrapper.write_text("\n".join([
        "// Written by tests/run_pilot_checks.py. The setting lasts for this session only.",
        "version 16",
        f"python set exec {stata_quote(ctx.python)}",
        f"cd {stata_quote(str(REPOSITORY))}",
        "do tests/verify_data360_offline.do",
        "tempname out",
        f"file open `out' using {stata_quote(str(marker))}, write text replace",
        f"file write `out' \"PASS {ctx.token} regression\" _n",
        "file close `out'",
    ]) + "\n", encoding="utf-8")
    moved_log = folder / f"{stem}.log"
    log = run_stata(ctx, folder, wrapper.name)
    expected_marker = f"PASS {ctx.token} regression"
    passed = marker.is_file() and marker.read_text(encoding="utf-8").strip() == expected_marker
    say(f"[regression/stata-offline] reported as {'PASS' if passed else 'FAILURE'}")
    say(f"    log: {moved_log}")
    say(log_tail(log, 6 if passed else 30))
    outcomes.append(Outcome("regression/stata-offline", passed,
                            "tests/verify_data360_offline.do from the repository root"))

    unit_log = folder / "unittest.log"
    with unit_log.open("w", encoding="utf-8") as stream:
        result = subprocess.run(
            [ctx.python, "-B", "-m", "unittest", "discover", "-s", "tests", "-v"], cwd=REPOSITORY,
            env=session_environment(folder / "home"), timeout=SESSION_TIMEOUT,
            check=False, stdin=subprocess.DEVNULL, stdout=stream, stderr=subprocess.STDOUT,
        )
    passed = result.returncode == 0
    say(f"[regression/python-unittest] reported as {'PASS' if passed else 'FAILURE'}")
    say(f"    log: {unit_log}")
    say(log_tail(unit_log.read_text(encoding="utf-8", errors="replace"), 6 if passed else 30))
    outcomes.append(Outcome("regression/python-unittest", passed,
                            "python -m unittest discover -s tests -v"))
    return outcomes


# ---- Command line -----------------------------------------------------------

def parse_arguments(arguments: list[str] | None = None) -> Namespace:
    parser = ArgumentParser(description="Run the stdata360 pilot checks outside the repository.")
    parser.add_argument("--case", nargs="+", required=True, choices=[*CASES, "all"],
                        help="One or more cases, or 'all'")
    parser.add_argument("--stata", required=True, help="Stata program that runs in batch mode")
    parser.add_argument("--python", required=True, help="Tested Python interpreter")
    parser.add_argument("--run-dir", required=True, type=Path,
                        help="New empty folder outside the repository")
    parser.add_argument("--source", default=str(REPOSITORY),
                        help="Folder or web address to install from (default: this repository)")
    parser.add_argument("--bare-python", help="Supported Python without py-xcore")
    parser.add_argument("--unsupported-python", help="Python outside the supported range")
    parser.add_argument("--old-python", help="Optional Python below 3.11")
    parser.add_argument("--reference", help="Reference CSV made in the same hour (live case)")
    parser.add_argument("--live", action="store_true", help="Also run cases that need the service")
    return parser.parse_args(arguments)


def prepare_run_dir(run_dir: Path) -> Path:
    """Create or accept the run folder; refuse one in the repository or with content."""
    resolved = run_dir.expanduser().resolve()
    if resolved == REPOSITORY or REPOSITORY in resolved.parents:
        raise ValueError(f"The run folder must be outside the repository: {resolved}")
    if resolved.exists() and (not resolved.is_dir() or any(resolved.iterdir())):
        raise ValueError(f"The run folder must be new or empty: {resolved}")
    resolved.mkdir(parents=True, exist_ok=True)
    return resolved


def main(arguments: list[str] | None = None) -> int:
    options = parse_arguments(arguments)
    try:
        run_dir = prepare_run_dir(options.run_dir)
    except (OSError, ValueError) as error:
        say(f"FAILURE: {error}")
        return 2
    source = options.source
    if not source.startswith(("http://", "https://")):
        source = str(Path(source).expanduser().resolve())

    def absolute(path: str | None) -> str | None:
        # Keep links as they are: a virtual environment's python is a link.
        return os.path.abspath(os.path.expanduser(path)) if path else None

    ctx = Context(
        stata=absolute(options.stata), python=absolute(options.python), run_dir=run_dir,
        source=source, bare_python=absolute(options.bare_python),
        unsupported_python=absolute(options.unsupported_python),
        old_python=absolute(options.old_python), reference=absolute(options.reference), live=options.live,
        token=secrets.token_hex(8),
    )
    requested = list(CASES) if "all" in options.case else list(dict.fromkeys(options.case))

    if "dialog-window" not in options.case and "dialog-window" in requested:
        requested.remove("dialog-window")

    before = record_environment(ctx, "environment-before")
    files_before = real_install_files(before)
    real_home_before = top_state(REAL_HOME)
    expected_packages = python_packages(ctx.python)
    outcomes: list[Outcome] = []
    if "error" in expected_packages or not expected_packages.get("py-xcore"):
        outcomes.append(Outcome("environment/tested-python-readable", False,
                                f"the tested Python's libraries could not be read: "
                                f"{expected_packages}"))
        expected_packages = {}
    # Compare names, sizes and times, so changes to the tested Python's
    # compiled files would be caught even if its library versions match.
    try:
        venv_folder: Path | None = tested_environment(ctx)
    except ValueError:
        venv_folder = None
    venv_before = tree_state(venv_folder) if venv_folder else []
    skipped: list[str] = []
    for name in requested:
        if name in LIVE_CASES and not ctx.live:
            if "all" in options.case:
                say(f"[{name}] SKIPPED: a live case runs only with --live.")
                skipped.append(name)
            else:
                say(f"[{name}] FAILURE: a live case runs only with --live.")
                outcomes.append(Outcome(name, False, "needs --live"))
            continue
        say(f"==== case: {name}")
        outcomes += CASES[name](ctx)
        intact = tested_python_intact(ctx, expected_packages)
        if intact:
            outcomes.append(Outcome(f"{name}/{intact.name}", intact.passed, intact.detail))
            if not intact.passed:
                say(f"[{name}] FAILURE: {intact.detail}")

    after = record_environment(ctx, "environment-after")
    files_after = real_install_files(after)
    recorded = bool(before.get("stata_version"))
    outcomes.append(Outcome("environment/recorded", recorded,
                            "Stata reported its version, edition, build date and system"))
    unchanged = recorded and all(before.get(key) == after.get(key) for key in PERMANENT_KEYS)
    outcomes.append(Outcome("environment/settings-unchanged", unchanged,
                            "a plain Stata session reports the same Python settings and "
                            "search path before and after the run"))
    outcomes.append(Outcome("environment/real-install-untouched", files_before == files_after,
                            f"{len(files_before)} {PACKAGE} file(s) in the user's real install "
                            f"and personal folders before, {len(files_after)} after"))
    if venv_folder:
        venv_after = tree_state(venv_folder)
        changed = sorted(set(venv_before) ^ set(venv_after))
        outcomes.append(Outcome("environment/tested-venv-unchanged", venv_after == venv_before,
                                f"{venv_folder}: {len(venv_before)} entries, "
                                f"{len(changed)} differ" + (f", first: {changed[0]}"
                                                            if changed else "")))
    outcomes.append(Outcome("environment/real-private-python-untouched",
                            top_state(REAL_HOME) == real_home_before,
                            f"{REAL_HOME} is unchanged ({len(real_home_before)} entries)"))

    environment = {
        "stata": {key: before.get(key, "") for key in ENVIRONMENT_KEYS},
        "profile_do_ran": before.get("profile_do_ran", "no"),
        "runner": {"platform": platform.platform(), "machine": platform.machine(),
                   "python": platform.python_version()},
        "tested_python": ctx.python,
        "tested_python_packages": python_packages(ctx.python),
        "install_source": ctx.source,
        "real_install_files_before": files_before,
        "real_install_files_after": files_after,
    }
    (run_dir / "environment.json").write_text(json.dumps(environment, indent=2) + "\n",
                                              encoding="utf-8")
    (run_dir / "results.json").write_text(json.dumps({
        "requested": requested, "skipped": skipped,
        "outcomes": [vars(outcome) for outcome in outcomes],
    }, indent=2) + "\n", encoding="utf-8")

    say("==== summary")
    for outcome in outcomes:
        say(f"{'ok    ' if outcome.passed else 'NOT ok'}  {outcome.name}: {outcome.detail}")
    say(f"Stata {before.get('stata_version', '?')} {before.get('edition_real', '?')}, "
        f"build {before.get('born_date', '?')}, {before.get('os', '?')} "
        f"{before.get('machine_type', '?')}; profile.do ran: {before.get('profile_do_ran')}")
    packages = environment["tested_python_packages"]
    say("Tested Python packages: " + ", ".join(f"{name} {version}"
                                                for name, version in packages.items()))
    say(f"Run folder: {run_dir}")
    failed = [outcome.name for outcome in outcomes if not outcome.passed]
    say("RESULT: " + ("all requested cases passed" if not failed else "FAILED: " + ", ".join(failed)))
    return 0 if not failed else 1


if __name__ == "__main__":
    sys.exit(main())
