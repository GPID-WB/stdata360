"""Run the stdata360 pilot checks in fresh Stata sessions outside the repository.

Stata and Python both look in the current folder first, so a session started
in the repository would test the working copy and not an installed package.
This runner therefore gives every Stata session its own working folder inside
a new run folder, points Stata's install folder (PLUS) at an empty folder
there for that session only, and installs the package with ``net install``.

Batch Stata returns success to the shell even when a do-file fails. Each test
do-file writes a pass marker as its last command; a missing marker is a
failure.

Example:
    python tests/run_pilot_checks.py --case install check \
        --stata <stata program> --python <tested python> \
        --run-dir <new empty folder outside the repository>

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
import shutil
import subprocess
import sys
import urllib.request
from argparse import ArgumentParser, Namespace
from collections.abc import Callable
from dataclasses import dataclass, field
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

    @property
    def source_is_web(self) -> bool:
        return self.source.startswith(("http://", "https://"))


@dataclass(frozen=True)
class Session:
    """One fresh Stata session that runs one scenario of a test do-file.

    ``python`` names the interpreter the session selects: ``tested``, ``bare``,
    ``unsupported``, or ``none`` (Stata is started with an emptied PATH, so it
    finds no Python at all). ``expect_failure`` is the failure label that must
    appear in the log when the session is meant to fail.
    """

    name: str
    do_file: str
    scenario: str
    python: str = "tested"
    source: str | None = None
    values: dict[str, str] = field(default_factory=dict)
    expect_failure: str = ""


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


def run_stata(ctx: Context, folder: Path, do_name: str, *, empty_path: bool = False) -> str:
    """Run one do-file in batch mode with ``folder`` as working folder; return the log."""
    environment = dict(os.environ, PYTHONDONTWRITEBYTECODE="1")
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


def session_python(ctx: Context, session: Session) -> str | None:
    """Return the interpreter path a session selects, or None for ``none``."""
    paths = {"tested": ctx.python, "bare": ctx.bare_python,
             "unsupported": ctx.unsupported_python, "none": None}
    if session.python not in paths:
        raise ValueError(f"Unknown session Python: {session.python}")
    if session.python != "none" and not paths[session.python]:
        raise ValueError(f"Session {session.name} needs --{session.python}-python")
    return paths[session.python]


def write_wrapper(ctx: Context, session: Session, folder: Path) -> Path:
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
        **session.values,
    }
    lines = [
        "// Written by tests/run_pilot_checks.py for one pilot session.",
        "// The two settings below last for this Stata session only.",
        "version 16",
        f"sysdir set PLUS {stata_quote(str(plus))}",
    ]
    interpreter = session_python(ctx, session)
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
    try:
        wrapper = write_wrapper(ctx, session, folder)
    except ValueError as error:
        say(f"[{name}] FAILURE: {error}")
        return Outcome(name, False, str(error))
    log = run_stata(ctx, folder, wrapper.name, empty_path=session.python == "none")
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
    say(f"[{name}] {detail} -> {'ok' if passed else 'NOT ok'}")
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
    log = run_stata(ctx, folder, "environment.do")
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
        result = subprocess.run([python, "-I", "-c", code, *DEPENDENCIES], capture_output=True,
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
    return run_sessions(ctx, "check", [
        Session("tested", "pilot_check.do", "tested"),
        Session("python-first", "pilot_check.do", "python_first"),
        Session("commit-warning", "pilot_check.do", "commit_warning"),
    ])


@case("guidance")
def guidance_case(ctx: Context) -> list[Outcome]:
    """Each setup problem, in its own fresh session."""
    return run_sessions(ctx, "guidance", [
        Session("no-python", "pilot_guidance.do", "no_python", python="none"),
        Session("unsupported-python", "pilot_guidance.do", "unsupported_python",
                python="unsupported"),
        Session("unsupported-python-started", "pilot_guidance.do",
                "unsupported_python_started", python="unsupported"),
        Session("pyxcore-missing", "pilot_guidance.do", "pyxcore_missing", python="bare"),
        Session("pyxcore-untested", "pilot_guidance.do", "pyxcore_untested"),
        Session("handoff-mismatch", "pilot_guidance.do", "handoff_mismatch"),
        Session("handoff-missing", "pilot_guidance.do", "handoff_missing"),
    ])


@case("get-offline")
def get_offline_case(ctx: Context) -> list[Outcome]:
    """``stdata360 get`` with a stand-in client: no network in any session."""
    return run_sessions(ctx, "get-offline", [
        Session("main", "pilot_get_offline.do", "main"),
        Session("errors", "pilot_get_offline.do", "errors"),
        Session("compare", "pilot_get_offline.do", "compare"),
    ])


@case("get-live", live=True)
def get_live_case(ctx: Context) -> list[Outcome]:
    """The Kenya download, compared with a reference saved in the same hour.

    Make the reference first with the tested Python, in a new folder of its
    own outside the repository and outside the run folder (the run folder must
    be new or empty):
    ``<tested python> tests/data360_reference.py <reference folder>/reference.csv``
    """
    if not ctx.reference:
        say("[get-live] FAILURE: a live run needs --reference <reference folder>/reference.csv, "
            "made in the same hour in a folder outside the run folder.")
        return [Outcome("get-live", False, "needs --reference")]
    return run_sessions(ctx, "get-live", [
        Session("kenya", "pilot_get_live.do", "live", values={"reference": ctx.reference}),
    ])


@case("regression")
def regression_case(ctx: Context) -> list[Outcome]:
    """The earlier verification checks, which must start in the repository root.

    Stata writes its batch log into the working folder, so the log is moved
    into the run folder as soon as Stata ends, whatever the result.
    """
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
    stray_log = REPOSITORY / f"{stem}.log"
    moved_log = folder / f"{stem}.log"
    try:
        subprocess.run(
            # Quoted, so that a run folder with spaces reaches Stata as one path.
            [ctx.stata, "-b", "do", f'"{wrapper}"'], cwd=REPOSITORY,
            env=dict(os.environ, PYTHONDONTWRITEBYTECODE="1"), timeout=SESSION_TIMEOUT,
            check=False, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except (subprocess.TimeoutExpired, OSError):
        pass
    finally:
        if stray_log.is_file():
            shutil.move(str(stray_log), str(moved_log))
    log = moved_log.read_text(encoding="utf-8", errors="replace") if moved_log.is_file() else ""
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
            [ctx.python, "-m", "unittest", "discover", "-s", "tests", "-v"], cwd=REPOSITORY,
            env=dict(os.environ, PYTHONDONTWRITEBYTECODE="1"), timeout=SESSION_TIMEOUT,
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
        reference=absolute(options.reference), live=options.live,
        token=secrets.token_hex(8),
    )
    requested = list(CASES) if "all" in options.case else list(dict.fromkeys(options.case))

    before = record_environment(ctx, "environment-before")
    files_before = real_install_files(before)
    outcomes: list[Outcome] = []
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
