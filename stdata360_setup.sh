#!/bin/sh
# stdata360 setup (Mac): make a private Python with py-xcore for stdata360.
#
# This is the reference copy, kept in the project and not installed.
# stdata360.ado holds the copy that users run (program stdata360_setup_script),
# because net install does not copy .sh files. A unit test keeps the two
# copies identical. Rules for this file: no backtick character, and no double
# quote followed by an apostrophe, because Stata would read either as its own
# syntax. In the ado-file copy, every dollar sign is written with a backslash.
#
# Usage:
#   /bin/sh stdata360_setup.sh <status file> <home> <python version>
#       <py-xcore address> <py-xcore version> <uv installer address> <constraints address>
#       [prepare|compile]
# Stata prepares first, then asks for compilation after showing progress.
#
# The only result is the status file: key=value lines, written under a
# temporary name and renamed at the end. The script always exits 0, because
# Stata's shell command does not report an exit status.
# Everything is written inside <home>; no shell profile and no Stata setting
# is changed. Setup deletes only what it made: <home>/python only when it holds
# a Python environment (or is a link or empty), and <home>/cache only when it
# holds setup's own marker file. A lock folder, <home>/setup.lock, stops a
# second setup from running in the same folder at the same time. Contacts: uv's installer site (only when no usable uv is found),
# uv's Python downloads, PyPI and the py-xcore address.

set -u

status_file=${1:-}
home=${2:-}
python_version=${3:-}
pyxcore_url=${4:-}
pyxcore_version=${5:-}
installer_url=${6:-}
constraints=${7:-}
phase=${8:-all}
if [ "$#" -eq 7 ] && [ -n "$status_file" ] && [ -f "$status_file.phase" ]; then
    IFS= read -r phase < "$status_file.phase" || phase=""
    if [ "$phase" = all ]; then phase=""; fi
fi

# Stata opened from the Dock does not get Terminal's PATH, so the places where
# uv usually lives are listed here. For tests only: STDATA360_SETUP_PATH, when
# set and not empty, replaces this whole PATH (it must still hold the system
# folders), so the tests can hide the uv of the computer they run on. An empty
# value is ignored.
PATH=${STDATA360_SETUP_PATH:-/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:${HOME:-/nonexistent}/.local/bin:${HOME:-/nonexistent}/.cargo/bin}
export PATH

# On macOS these two can point a Python at another one's libraries, even with -I.
# Setup would then judge a good private Python as broken and rebuild it.
unset __PYVENV_LAUNCHER__ PYTHONEXECUTABLE

log=""
locked=0
uv=""
python_exec=""
found_python=""
found_pyxcore=""
compiled=""
ready_tmp=""
ready_status=""

cleanup() {
    if [ "$locked" = 1 ]; then
        if [ -n "$ready_tmp" ]; then rm -f -- "$ready_tmp"; fi
        if [ -d "$home/setup.lock/compiled" ]; then rm -rf -- "$home/setup.lock/compiled"; fi
        remove_cache
        rmdir -- "$home/setup.lock" 2>/dev/null
    fi
}

# Keep a complete result even if the disk fills during compilation.
write_status() {
    {
        printf 'status=%s\n' "$1"
        printf 'step=%s\n' "${2:-}"
        printf 'uv=%s\n' "$uv"
        printf 'python_exec=%s\n' "$python_exec"
        printf 'python_version=%s\n' "$found_python"
        printf 'pyxcore_version=%s\n' "$found_pyxcore"
        printf 'compiled=%s\n' "$compiled"
        printf 'log=%s\n' "$log"
        printf 'home=%s\n' "$home"
    } > "$status_file.tmp" 2>/dev/null &&
    mv -f -- "$status_file.tmp" "$status_file" 2>/dev/null || {
        rm -f -- "$status_file.tmp" 2>/dev/null
        return 1
    }
}

# finish <status> [<step>]: write the status file and stop. Always exit 0.
finish() {
    cleanup
    write_status "$@"
    exit 0
}

interrupted() {
    trap '' HUP INT TERM
    echo "Setup interrupted."
    if [ -n "$ready_status" ] && [ -f "$ready" ]; then
        compiled=failed
        finish "$ready_status"
    fi
    cleanup
    exit 0
}

# remove_cache: delete <home>/cache, but only if setup made it.
remove_cache() {
    if [ -f "$home/cache/stdata360-cache" ]; then rm -rf -- "$home/cache"; fi
}

# usable_uv <program>: can this uv make an environment with its own Python?
# Tested by asking for the option, not by comparing version numbers.
usable_uv() {
    [ -n "$1" ] && [ -x "$1" ] && "$1" venv --help 2>/dev/null | grep -q -e --managed-python
}

# describe <python>: print the Python version, its chip type, the py-xcore
# version and the address py-xcore was installed from (empty unless it came
# from an archive). -B: write no compiled files while doing so.
# matches <found>: is the found environment the one needed? Same Python
# major.minor as asked for, same chip type as this computer runs Stata with,
# same py-xcore version and same address.
describe() {
    exec_path=$1
    shift
    "$exec_path" -I -B "$@" -c 'import importlib.metadata as m, json, platform, py_xcore; d = m.distribution("py-xcore"); r = json.loads(d.read_text("direct_url.json") or "{}"); print(platform.python_version(), platform.machine(), d.version, r.get("url", "") if "archive_info" in r else "")'
}

matches() {
    found_minor=$(printf '%s' "${1%% *}" | cut -d. -f1-2)
    [ -n "$1" ] && [ "$found_minor" = "$python_version" ] && [ "${1#* }" = "$expected" ]
}

# Keep the old ready file in place until the replacement is complete.
write_ready() {
    ready_tmp=$(mktemp "$env/.stdata360-ready.XXXXXX") || return 1
    {
        printf 'pyxcore_version=%s\npyxcore_url=%s\npyxcore_constraints=%s\n' "$pyxcore_version" "$pyxcore_url" "$constraints" &&
        if [ "$#" -gt 0 ]; then printf '%s\n' "$1"; fi
    } > "$ready_tmp" && chmod 644 "$ready_tmp" && mv -f -- "$ready_tmp" "$ready" || return 1
    ready_tmp=""
}

compile_python() {
    "$python_exec" -I -B -X utf8 - "$home" "$env" "$1" <<'PYTHON'
import compileall
from importlib.machinery import SourceFileLoader, SourcelessFileLoader
from importlib.util import MAGIC_NUMBER, cache_from_source, find_spec, source_hash
import os
from pathlib import Path
from py_compile import PycInvalidationMode
import shutil
import sys
import sysconfig

home, env = (Path(p).resolve() for p in sys.argv[1:3])
action = sys.argv[3]


def within(path, folder):
    # APFS can give the same folder several spellings.
    return any(parent.exists() and parent.samefile(folder)
               for parent in path.resolve().parents)


def check_cache(source, cache):
    with open(cache, "rb") as file:
        expected = MAGIC_NUMBER + b"\x03\x00\x00\x00" + source_hash(source.read_bytes())
        if file.read(16) != expected:
            raise ImportError(f"Invalid checked-hash file: {cache}.")
    SourcelessFileLoader(source.stem, str(cache)).get_code(source.stem)


if action == "present":
    spec = find_spec("py_xcore")
    if not spec or not isinstance(spec.loader, SourceFileLoader):
        sys.exit(1)
    source = Path(spec.origin)
    try:
        check_cache(source, cache_from_source(source))
    except (OSError, ImportError, EOFError, ValueError, TypeError):
        sys.exit(1)
    sys.exit(0)

paths = sysconfig.get_paths()
folders = {Path(paths[k]).resolve(strict=True) for k in
           ("stdlib", "platstdlib", "purelib", "platlib")}
for folder in sorted(folders | {env}):
    if not within(folder, home):
        sys.exit(f"No files compiled: {folder} is outside {home}.")

# Keep about 60 MB free beyond the measured 70 MB of compiled files.
minimum = 128_000_000
if shutil.disk_usage(home).free < minimum:
    sys.exit(f"No files compiled: at least 128 MB of free space is needed in {home}.")

roots = []
for folder in sorted(folders, key=lambda path: (len(path.parts), path)):
    if not any(folder.samefile(root) or within(folder, root) for root in roots):
        roots.append(folder)

# A linked cache folder can send writes outside home even with safe roots.
files = []
for root in roots:
    for folder, dirs, names in os.walk(root):
        if "__pycache__" in dirs:
            dirs.remove("__pycache__")
        if not within(Path(folder) / "__pycache__", home):
            sys.exit(f"No files compiled: the cache beside {folder} is outside {home}.")
        for name in sorted(names):
            source = Path(folder) / name
            if (source.suffix == ".py" and source.is_file() and
                    (not source.is_symlink() or within(source, home))):
                files.append(source)

if action == "plan":
    sys.exit(0)

# Compile on the same volume under the lock. If writing fails, setup can
# remove the whole staging folder without touching earlier compiled files.
stage = home / "setup.lock" / "compiled"
stage.mkdir()
sys.pycache_prefix = str(stage)
import pandas.io.stata
import py_xcore
import pysdmx.model

sources = set()
for module in tuple(sys.modules.values()):
    spec = getattr(module, "__spec__", None)
    if spec and isinstance(spec.loader, SourceFileLoader):
        source = Path(spec.origin)
        if not within(source, home):
            sys.exit(f"No files compiled: {source} is outside {home}.")
        sources.add(source.parent.resolve() / source.name)

staged = {}
for source in files:
    if compileall.compile_file(source, quiet=1, force=True,
                               invalidation_mode=PycInvalidationMode.CHECKED_HASH):
        staged[source] = Path(cache_from_source(source))
    else:
        # compileall reports both syntax and write errors as false. Broken
        # unused examples are fine; an actual write error stops the step.
        try:
            compile(source.read_bytes(), str(source), "exec")
        except SyntaxError:
            continue
        sys.exit(f"Could not write a compiled file for {source}.")

for source in sorted(sources):
    check_cache(source, cache_from_source(source))

sys.pycache_prefix = None
destinations = {cache: Path(cache_from_source(source)) for source, cache in staged.items()}
for target in destinations.values():
    if target.is_symlink() or (target.exists() and not target.is_file()):
        sys.exit(f"Could not replace {target}.")

published = []
try:
    for cache, target in destinations.items():
        target.parent.mkdir(exist_ok=True)
        cache.replace(target)
        published.append(target)
except OSError:
    # These are optional files written by this run. Free their space too.
    for target in published:
        try:
            target.unlink()
        except OSError as error:
            print(error, file=sys.stderr)
    raise

print(f"Checked compiled files for {len(sources)} imported modules.")
PYTHON
}

compile_ready() {
    compiled=failed
    if [ "$(sed -n '4p' "$ready")" = "compiled=checked-hash" ] && compile_python present; then
        compiled=present
    elif [ "$phase" = prepare ]; then
        if compile_python plan; then compiled=pending; fi
    elif write_status "$ready_status" && compile_python run &&
         write_ready 'compiled=checked-hash'; then
        compiled=made
    fi
    if [ "$compiled" = failed ]; then
        echo "Compiling did not finish. Python is ready; see this log for the reason."
    fi
}

# ---- Arguments, folder and log ----
if [ -z "$status_file" ]; then exit 0; fi
case "$#:$phase" in
    7:all|7:prepare|7:compile|8:prepare|8:compile) ;;
    *) finish failed arguments ;;
esac
for value in "$home" "$python_version" "$pyxcore_url" "$pyxcore_version" "$installer_url" "$constraints"; do
    if [ -z "$value" ]; then finish failed arguments; fi
done
# Only a full path: a relative one, or one starting with ~, would point
# somewhere else than the user meant.
case "$home" in
    /*) ;;
    *) finish failed arguments ;;
esac
mkdir -p -- "$home" 2>/dev/null || finish failed folder
log=$home/setup.log
{
    printf '\n==== stdata360 setup, %s\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
    printf 'home=%s\npython=%s\npy-xcore=%s %s\nPATH=%s\n' "$home" "$python_version" "$pyxcore_version" "$pyxcore_url" "$PATH"
} >> "$log" 2>/dev/null || { log=""; finish failed log; }
exec >> "$log" 2>&1

# ---- One setup at a time ----
if ! mkdir -- "$home/setup.lock" 2>/dev/null; then
    echo "Another setup is using this folder ($home/setup.lock exists)."
    finish failed busy
fi
locked=1
trap interrupted HUP INT TERM

# ---- System ----
if [ "$(uname -s)" != "Darwin" ]; then finish unsupported_system system; fi
# The chip type Stata runs with (a child process runs with the same one). The
# Python must match it, whatever chip type the uv program found was built for.
case "$(uname -m)" in
    arm64) machine=arm64; uv_machine=aarch64 ;;
    x86_64) machine=x86_64; uv_machine=x86_64 ;;
    *) finish unsupported_system system ;;
esac

# ---- Setup's own folders ----
env=$home/python
ready=$env/stdata360-ready
if [ -e "$home/cache" ] && [ ! -f "$home/cache/stdata360-cache" ]; then
    echo "$home/cache exists and was not made by setup. Nothing was deleted."
    finish failed not_ours
fi
if [ -d "$env" ] && [ ! -L "$env" ] && [ ! -f "$env/pyvenv.cfg" ] && [ ! -f "$ready" ] && [ -n "$(ls -A -- "$env" 2>/dev/null)" ]; then
    echo "$env exists and does not hold a Python environment. Nothing was deleted."
    finish failed not_ours
fi
if [ -e "$env" ] && [ ! -d "$env" ] && [ ! -L "$env" ]; then
    echo "$env exists and is not a folder. Nothing was deleted."
    finish failed not_ours
fi

# ---- Already set up? ----
# Do this before looking for uv: upgrading a working Python needs no downloads.
expected="$machine $pyxcore_version $pyxcore_url"
if [ -f "$ready" ] && [ -x "$env/bin/python" ]; then
    # A cut-off compiled file must not force a rebuild of working sources.
    found=$(describe "$env/bin/python") ||
        found=$(describe "$env/bin/python" -X "pycache_prefix=$home/setup.lock/source-only") || found=""
    if matches "$found" && grep -Fxq "pyxcore_constraints=$constraints" "$ready"; then
        python_exec=$env/bin/python
        found_python=${found%% *}
        found_pyxcore=$pyxcore_version
        ready_status=already
        echo "Already set up: $found"
        compile_ready
        finish already
    fi
    echo "The private Python differs from the one needed (found: $found). Rebuilding."
fi
# The second pass may race with another setup. Never rebuild here.
if [ "$phase" = compile ]; then finish failed verify; fi

mkdir -p -- "$home/cache" && : > "$home/cache/stdata360-cache" || finish failed cache
# Every uv call keeps its downloads in setup's cache, its Pythons in setup's
# folder, and copies files instead of linking them into the cache, which setup
# removes at the end.
UV_CACHE_DIR=$home/cache
UV_PYTHON_INSTALL_DIR=$home/pythons
UV_LINK_MODE=clone
export UV_CACHE_DIR UV_PYTHON_INSTALL_DIR UV_LINK_MODE

# ---- uv ----
for candidate in "$home/uv/uv" "$(command -v uv 2>/dev/null)"; do
    if usable_uv "$candidate"; then uv=$candidate; break; fi
done
if [ -z "$uv" ]; then
    echo "No usable uv found. Installing uv into $home/uv with the official installer."
    installer=$home/uv-installer.sh
    if ! /usr/bin/curl -fsSL -o "$installer" "$installer_url"; then
        rm -f -- "$installer"
        finish uv_unavailable uv
    fi
    if ! UV_UNMANAGED_INSTALL=$home/uv UV_NO_MODIFY_PATH=1 /bin/sh "$installer"; then
        rm -f -- "$installer"
        finish uv_unavailable uv
    fi
    rm -f -- "$installer"
    usable_uv "$home/uv/uv" || finish uv_unavailable uv
    uv=$home/uv/uv
fi
echo "uv: $uv"
"$uv" --version

# ---- Build ----
# No trailing slash: if the folder is a link, only the link is removed.
rm -rf -- "$env" || finish failed python
if ! "$uv" venv --no-config --managed-python --python "cpython-$python_version-macos-$uv_machine-none" "$env"; then
    finish failed python
fi
if ! "$uv" pip install --no-config --python "$env/bin/python" "py-xcore @ $pyxcore_url" -c "$constraints"; then
    finish failed pyxcore
fi
# Record the exact library versions installed, for later comparison.
echo "Installed libraries:"
"$uv" pip list --no-config --python "$env/bin/python" --format freeze
# The cache goes before the check, so the check sees the Python as it stays.
remove_cache
found=$(describe "$env/bin/python") || found=""
echo "Installed: $found"
if ! matches "$found"; then finish failed verify; fi
python_exec=$env/bin/python
found_python=${found%% *}
found_pyxcore=$pyxcore_version
# Publish a usable Python first so an interruption only leaves compiling to do.
ready_status=ready
write_ready || finish failed ready
compile_ready
finish ready
