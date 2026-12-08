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
#       <py-xcore address> <py-xcore version> <uv installer address>
#
# The only result is the status file: key=value lines, written under a
# temporary name and renamed at the end. The script always exits 0, because
# Stata's shell command does not report an exit status.
# Everything is written inside <home>; no shell profile and no Stata setting
# is changed. Contacts: uv's installer site (only when no usable uv is found),
# uv's Python downloads, PyPI and the py-xcore address.

set -u

status_file=${1:-}
home=${2:-}
python_version=${3:-}
pyxcore_url=${4:-}
pyxcore_version=${5:-}
installer_url=${6:-}

# Stata opened from the Dock does not get Terminal's PATH, so the places where
# uv usually lives are listed here. STDATA360_SETUP_PATH replaces the list; the
# tests use it to hide the uv of the computer they run on.
PATH=${STDATA360_SETUP_PATH:-/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin:${HOME:-/nonexistent}/.local/bin:${HOME:-/nonexistent}/.cargo/bin}
export PATH

log=""
uv=""
python_exec=""
found_python=""
found_pyxcore=""

# finish <status> [<step>]: write the status file and stop. Always exit 0.
finish() {
    case "$1" in
        failed|uv_unavailable)
            if [ -n "$home" ]; then rm -rf -- "$home/cache"; fi
            ;;
    esac
    {
        printf 'status=%s\n' "$1"
        printf 'step=%s\n' "${2:-}"
        printf 'uv=%s\n' "$uv"
        printf 'python_exec=%s\n' "$python_exec"
        printf 'python_version=%s\n' "$found_python"
        printf 'pyxcore_version=%s\n' "$found_pyxcore"
        printf 'log=%s\n' "$log"
        printf 'home=%s\n' "$home"
    } > "$status_file.tmp" 2>/dev/null
    mv -f -- "$status_file.tmp" "$status_file" 2>/dev/null
    exit 0
}

# usable_uv <program>: can this uv make an environment with its own Python?
# Tested by asking for the option, not by comparing version numbers.
usable_uv() {
    [ -n "$1" ] && [ -x "$1" ] && "$1" venv --help 2>/dev/null | grep -q -e --managed-python
}

# describe <python>: print the Python version, the py-xcore version and the
# address py-xcore was installed from (empty unless it came from an archive).
describe() {
    "$1" -I -c 'import importlib.metadata as m, json, platform, py_xcore; d = m.distribution("py-xcore"); r = json.loads(d.read_text("direct_url.json") or "{}"); print(platform.python_version(), d.version, r.get("url", "") if "archive_info" in r else "")'
}

# ---- Arguments, folder and log ----
if [ -z "$status_file" ]; then exit 0; fi
if [ "$#" -ne 6 ]; then finish failed arguments; fi
for value in "$home" "$python_version" "$pyxcore_url" "$pyxcore_version" "$installer_url"; do
    if [ -z "$value" ]; then finish failed arguments; fi
done
mkdir -p -- "$home" 2>/dev/null || finish failed folder
log=$home/setup.log
{
    printf '\n==== stdata360 setup, %s\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
    printf 'home=%s\npython=%s\npy-xcore=%s %s\nPATH=%s\n' "$home" "$python_version" "$pyxcore_version" "$pyxcore_url" "$PATH"
} >> "$log" 2>/dev/null || { log=""; finish failed log; }
exec >> "$log" 2>&1

# ---- System ----
if [ "$(uname -s)" != "Darwin" ]; then finish unsupported_system system; fi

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

# ---- Already set up? ----
env=$home/python
ready=$env/stdata360-ready
expected="$pyxcore_version $pyxcore_url"
if [ -f "$ready" ] && [ -x "$env/bin/python" ]; then
    found=$(describe "$env/bin/python") || found=""
    if [ -n "$found" ] && [ "${found#* }" = "$expected" ]; then
        python_exec=$env/bin/python
        found_python=${found%% *}
        found_pyxcore=$pyxcore_version
        echo "Already set up: $found"
        finish already
    fi
    echo "The private Python differs from the one needed (found: $found). Rebuilding."
fi

# ---- Build ----
# No trailing slash: if the folder is a link, only the link is removed.
rm -rf -- "$env" || finish failed python
if ! UV_PYTHON_INSTALL_DIR=$home/pythons UV_CACHE_DIR=$home/cache "$uv" venv --no-config --managed-python --python "$python_version" "$env"; then
    finish failed python
fi
if ! UV_PYTHON_INSTALL_DIR=$home/pythons UV_CACHE_DIR=$home/cache "$uv" pip install --no-config --python "$env/bin/python" "py-xcore @ $pyxcore_url"; then
    finish failed pyxcore
fi
found=$(describe "$env/bin/python") || found=""
echo "Installed: $found"
if [ -z "$found" ] || [ "${found#* }" != "$expected" ]; then finish failed verify; fi
rm -rf -- "$home/cache"
python_exec=$env/bin/python
found_python=${found%% *}
found_pyxcore=$pyxcore_version
# Last step: the ready file marks a complete private Python.
printf 'pyxcore_version=%s\npyxcore_url=%s\n' "$pyxcore_version" "$pyxcore_url" > "$ready" || finish failed ready
finish ready
