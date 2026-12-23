"""Offline tests for the setup script ``stdata360_setup.sh`` and its ado-file copy.

Each test runs the real script with ``/bin/sh`` in a new temporary folder:
a stand-in home folder (``HOME``, with shell profile files to compare
afterwards), stdata360's folder (``<home>``, with a space in its name), a
stand-in uv and, where needed, a stand-in uv installer reached by a
``file://`` address. ``STDATA360_SETUP_PATH`` replaces the script's list of
program folders, so the computer's own uv is never found. Nothing is
downloaded, and the real ``~/.local/share/stdata360`` and the project
``.venv`` are never touched.
"""

from __future__ import annotations

import os
import platform
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from io import BytesIO
from pathlib import Path
from unittest.mock import patch

PACKAGE_ROOT = Path(__file__).resolve().parents[1]
SCRIPT = PACKAGE_ROOT / "stdata360_setup.sh"
COMMAND_FILE = PACKAGE_ROOT / "stdata360.ado"
sys.path.insert(0, str(Path(__file__).resolve().parent))
try:
    import run_pilot_checks
    import setup_script_copy
finally:
    sys.path.pop(0)

PYTHON = "3.13"
PYXCORE = "0.9.0"
ARCHIVE = "https://github.com/tonyfujs/py-xcore/archive/refs/tags/v0.9.0.zip"
CONSTRAINTS = "https://github.com/tonyfujs/py-xcore/releases/download/v0.9.0/constraints.txt"
# The chip type the script runs with, as uname -m and Python both name it, and
# as uv names it in a Python request.
MACHINE = platform.machine()
OTHER_MACHINE = "x86_64" if MACHINE == "arm64" else "arm64"
UV_REQUEST = f"cpython-{PYTHON}-macos-{'aarch64' if MACHINE == 'arm64' else MACHINE}-none"
GOOD_ANSWER = f"3.13.14 {MACHINE} {PYXCORE} {ARCHIVE}"
SYSTEM_PATH = "/usr/bin:/bin:/usr/sbin:/sbin"
PROFILES = {".zshrc": "export KEEP=1\n", ".bash_profile": "# keep\n", ".profile": "# keep\n"}

# A stand-in uv. It records each call and its uv settings in uv-calls.log in
# its own folder's parent, and obeys a few test settings:
#   STANDIN_FAIL=venv|pip   fail at that step
#   STANDIN_BUILD_ANSWER    what the Python it creates prints when asked
# For "venv", it creates <env>/bin/python, a stand-in that prints the answer
# and fails when the answer is empty. Both steps create something in the
# cache folder, so its removal can be checked.
STANDIN_UV = r"""#!/bin/sh
calls="$STANDIN_CALLS"
printf 'uv %s | PYDIR=%s CACHE=%s LINK=%s\n' "$*" "${UV_PYTHON_INSTALL_DIR:-}" "${UV_CACHE_DIR:-}" "${UV_LINK_MODE:-}" >> "$calls"
case "$1" in
    --version) echo "uv 0.0.0 (stand-in)" ;;
    venv)
        if [ "${2:-}" = "--help" ]; then echo "      --managed-python"; exit 0; fi
        if [ "${STANDIN_FAIL:-}" = "venv" ]; then exit 3; fi
        for last in "$@"; do :; done
        mkdir -p "$UV_CACHE_DIR/archive" "$UV_PYTHON_INSTALL_DIR" "$last/bin"
        echo "home = $UV_PYTHON_INSTALL_DIR" > "$last/pyvenv.cfg"
        {
            echo '#!/bin/sh'
            echo "answer='${STANDIN_BUILD_ANSWER:-}'"
            echo 'if [ -z "$answer" ]; then exit 1; fi'
            echo 'echo "$answer"'
        } > "$last/bin/python"
        chmod +x "$last/bin/python"
        ;;
    pip)
        if [ "${STANDIN_FAIL:-}" = "pip" ]; then exit 4; fi
        mkdir -p "$UV_CACHE_DIR/wheels"
        ;;
esac
exit 0
"""

# An older uv: its "venv --help" does not mention --managed-python.
OLD_UV = r"""#!/bin/sh
printf 'old-uv %s\n' "$*" >> "$STANDIN_CALLS"
if [ "$1" = "venv" ] && [ "${2:-}" = "--help" ]; then echo "      --python"; exit 0; fi
exit 0
"""


def write_program(path: Path, text: str) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return path


def tree(folder: Path) -> dict[str, bytes]:
    """Every file below ``folder`` with its content (links are followed)."""
    return {str(path.relative_to(folder)): path.read_bytes()
            for path in sorted(folder.rglob("*")) if path.is_file()}


class SetupScriptCase(unittest.TestCase):
    """A fresh temporary folder per test, and a runner for the script."""

    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp(prefix="stdata360 setup test "))
        self.addCleanup(shutil.rmtree, self.root, ignore_errors=True)
        self.user = self.root / "user home"
        for name, text in PROFILES.items():
            (self.user / name).parent.mkdir(parents=True, exist_ok=True)
            (self.user / name).write_text(text, encoding="utf-8")
        self.user_before = tree(self.user)
        self.home = self.root / "stdata home"
        self.env = self.home / "python"
        self.status = self.root / "status file.txt"
        self.calls = self.root / "uv-calls.log"
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.installer_record = self.root / "installer.txt"
        self.extra_env: dict[str, str] = {"STANDIN_BUILD_ANSWER": GOOD_ANSWER}

    def tearDown(self) -> None:
        # Shell profiles and every other file in the user's home folder are
        # unchanged, whatever the case (C5).
        self.assertEqual(tree(self.user), self.user_before)

    # ---- stand-ins ----

    def add_uv(self) -> Path:
        return write_program(self.bin / "uv", STANDIN_UV)

    def add_old_uv(self) -> Path:
        return write_program(self.bin / "uv", OLD_UV)

    def installer(self, *, works: bool = True) -> str:
        """A file:// address of a stand-in installer for uv."""
        lines = [
            "#!/bin/sh",
            f"printf 'UV_UNMANAGED_INSTALL=%s\\nUV_NO_MODIFY_PATH=%s\\nHOME=%s\\n' "
            f"\"${{UV_UNMANAGED_INSTALL:-}}\" \"${{UV_NO_MODIFY_PATH:-}}\" \"$HOME\" "
            f"> '{self.installer_record}'",
        ]
        if works:
            lines += ['mkdir -p "$UV_UNMANAGED_INSTALL"',
                      f"cat > \"$UV_UNMANAGED_INSTALL/uv\" <<'STANDIN'\n{STANDIN_UV}STANDIN",
                      'chmod +x "$UV_UNMANAGED_INSTALL/uv"']
        else:
            lines.append("exit 1")
        path = write_program(self.root / "installer folder" / "install.sh",
                             "\n".join(lines) + "\n")
        return path.as_uri()

    def missing_installer(self) -> str:
        return (self.root / "no such installer.sh").as_uri()

    def existing_env(self, answer: str, *, ready: bool) -> None:
        """An environment left by an earlier setup, answering ``answer``."""
        write_program(self.env / "bin" / "python", f"#!/bin/sh\necho '{answer}'\n")
        (self.env / "pyvenv.cfg").write_text("home = /earlier\n", encoding="utf-8")
        if ready:
            (self.env / "stdata360-ready").write_text(
                f"pyxcore_version={PYXCORE}\npyxcore_url={ARCHIVE}\n"
                f"pyxcore_constraints={CONSTRAINTS}\n", encoding="utf-8")

    # ---- running ----

    def run_script(self, *arguments: str, installer: str | None = None) -> dict[str, str]:
        """Run the script and return the status file as a dictionary."""
        if not arguments:
            arguments = (str(self.status), str(self.home), PYTHON, ARCHIVE, PYXCORE,
                         installer or self.missing_installer(), CONSTRAINTS)
        environment = {
            "HOME": str(self.user),
            "STDATA360_SETUP_PATH": f"{self.bin}:{SYSTEM_PATH}",
            "STANDIN_CALLS": str(self.calls),
            **self.extra_env,
        }
        result = subprocess.run(["/bin/sh", str(SCRIPT), *arguments], env=environment,
                                capture_output=True, text=True, timeout=120, check=False,
                                stdin=subprocess.DEVNULL)
        # The script always exits 0; the status file is its only result (F2).
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(Path(str(self.status) + ".tmp").exists())
        if not self.status.is_file():
            return {}
        values = {}
        for line in self.status.read_text(encoding="utf-8").splitlines():
            key, _, value = line.partition("=")
            values[key] = value
        self.status.unlink()
        return values

    def uv_calls(self) -> list[str]:
        if not self.calls.is_file():
            return []
        return self.calls.read_text(encoding="utf-8").splitlines()

    def assert_ready(self, values: dict[str, str]) -> None:
        self.assertEqual(values["status"], "ready", values)
        self.assertEqual(values["step"], "")
        self.assertEqual(values["python_exec"], str(self.env / "bin" / "python"))
        self.assertEqual(values["python_version"], "3.13.14")
        self.assertEqual(values["pyxcore_version"], PYXCORE)
        self.assertEqual(values["log"], str(self.home / "setup.log"))
        self.assertEqual(values["home"], str(self.home))
        ready = self.env / "stdata360-ready"
        self.assertTrue(ready.is_file())
        self.assertEqual(ready.read_text(encoding="utf-8"),
                         f"pyxcore_version={PYXCORE}\npyxcore_url={ARCHIVE}\npyxcore_constraints={CONSTRAINTS}\n")
        # The uv cache is removed after a successful run.
        self.assertFalse((self.home / "cache").exists())

    def assert_failed(self, values: dict[str, str], status: str, step: str) -> None:
        self.assertEqual((values.get("status"), values.get("step")), (status, step), values)
        self.assertFalse((self.env / "stdata360-ready").exists())
        self.assertFalse((self.home / "cache").exists())
        self.assertEqual(values["python_exec"], "")


class FindUvTests(SetupScriptCase):
    def test_found_uv_builds_a_ready_environment(self) -> None:
        uv = self.add_uv()
        values = self.run_script()
        self.assert_ready(values)
        self.assertEqual(values["uv"], str(uv))
        calls = [call for call in self.uv_calls() if "--help" not in call]
        pythons, cache = self.home / "pythons", self.home / "cache"
        settings = f"| PYDIR={pythons} CACHE={cache} LINK=clone"
        # The Python asked for names the chip type Stata runs with.
        self.assertIn(f"uv venv --no-config --managed-python --python {UV_REQUEST} {self.env} "
                      f"{settings}", calls)
        self.assertIn(f"uv pip install --no-config --python {self.env}/bin/python "
                      f"py-xcore @ {ARCHIVE} -c {CONSTRAINTS} {settings}", calls)
        # Every uv call keeps its cache in setup's folder.
        self.assertTrue(all(call.endswith(settings) for call in calls), calls)
        self.assertFalse(self.installer_record.exists())
        # The log records the library versions installed.
        log = (self.home / "setup.log").read_text(encoding="utf-8")
        self.assertIn("Installed libraries:", log)
        # The lock is gone once setup ends.
        self.assertFalse((self.home / "setup.lock").exists())

    def test_without_uv_the_installer_puts_uv_in_stdata360s_folder(self) -> None:
        values = self.run_script(installer=self.installer())
        self.assert_ready(values)
        self.assertEqual(values["uv"], str(self.home / "uv" / "uv"))
        record = self.installer_record.read_text(encoding="utf-8")
        self.assertIn(f"UV_UNMANAGED_INSTALL={self.home / 'uv'}\n", record)
        self.assertIn("UV_NO_MODIFY_PATH=1\n", record)
        # The downloaded installer does not stay behind.
        self.assertFalse((self.home / "uv-installer.sh").exists())

    def test_uv_without_managed_python_is_replaced_by_a_private_uv(self) -> None:
        self.add_old_uv()
        values = self.run_script(installer=self.installer())
        self.assert_ready(values)
        self.assertEqual(values["uv"], str(self.home / "uv" / "uv"))
        self.assertTrue(self.installer_record.exists())
        self.assertFalse(any(call.startswith("old-uv venv --no-config") for call in self.uv_calls()))

    def test_private_uv_is_found_first(self) -> None:
        self.assert_ready(self.run_script(installer=self.installer()))
        self.installer_record.unlink()
        (self.env / "stdata360-ready").unlink()
        self.add_old_uv()
        values = self.run_script(installer=self.missing_installer())
        self.assert_ready(values)
        self.assertEqual(values["uv"], str(self.home / "uv" / "uv"))
        self.assertFalse(self.installer_record.exists())
        self.assertFalse(any(call.startswith("old-uv") for call in self.uv_calls()))

    def test_installer_download_failure_gives_uv_unavailable(self) -> None:
        values = self.run_script(installer=self.missing_installer())
        self.assert_failed(values, "uv_unavailable", "uv")
        self.assertFalse(self.env.exists())
        self.assertFalse((self.home / "uv-installer.sh").exists())

    def test_installer_failure_gives_uv_unavailable(self) -> None:
        values = self.run_script(installer=self.installer(works=False))
        self.assert_failed(values, "uv_unavailable", "uv")
        self.assertTrue(self.installer_record.exists())
        self.assertFalse(self.env.exists())


class InstalledVersionsTests(unittest.TestCase):
    def check_versions(self, python, numpy, constraints):
        with tempfile.TemporaryDirectory() as folder:
            site = Path(folder) / f"python/lib/python{python}/site-packages"
            for name, version in (("numpy", numpy), ("py-xcore", PYXCORE)):
                info = site / f"{name}-{version}.dist-info"
                info.mkdir(parents=True)
                (info / "METADATA").write_text(f"Name: {name}\nVersion: {version}\n")
            with patch.object(run_pilot_checks.urllib.request, "urlopen",
                              return_value=BytesIO(constraints.encode())):
                return run_pilot_checks.check_installed_versions(Path(folder))

    def test_numpy_depends_on_installed_python(self):
        # The last line is copied from the 0.9.0 list: it is for other systems.
        constraints = ("numpy==2.2.6 ; python_full_version < '3.14'\n"
                       "numpy==2.3.0 ; python_full_version >= '3.14'\n"
                       "tzdata==2026.3 ; sys_platform == 'emscripten' or sys_platform == 'win32'\n")
        for python, expected, wrong in (("3.13", "2.2.6", "2.3.0"), ("3.14", "2.3.0", "2.2.6")):
            with self.subTest(python=python):
                self.assertTrue(self.check_versions(python, expected, constraints).passed)
                self.assertFalse(self.check_versions(python, wrong, constraints).passed)

    def test_system_condition_applies_only_to_this_system(self):
        for system, passed in ((sys.platform, True), ("win32", False)):
            with self.subTest(system=system):
                line = f"numpy==2.2.6 ; sys_platform == 'emscripten' or sys_platform == '{system}'"
                self.assertEqual(self.check_versions("3.13", "2.2.6", line).passed, passed)

    def test_unsupported_condition_fails_even_for_matching_version(self):
        for condition in ("platform_machine == 'arm64'", "sys_platform == 'win32' or os_name == 'posix'"):
            with self.subTest(condition=condition):
                result = self.check_versions("3.13", "2.2.6", f"numpy==2.2.6 ; {condition}")
                self.assertFalse(result.passed)
                self.assertIn(condition, result.detail)


class RerunTests(SetupScriptCase):
    def test_ready_requires_exact_constraints_line(self):
        self.add_uv()
        self.assert_ready(self.run_script())
        ready = self.env / "stdata360-ready"
        prefix = f"pyxcore_version={PYXCORE}\npyxcore_url={ARCHIVE}\n"
        for line, expected in [("", "ready"), (f"pyxcore_constraints={CONSTRAINTS}.old", "ready"),
                               (f"pyxcore_constraints={CONSTRAINTS}", "already")]:
            with self.subTest(line=line):
                ready.write_text(prefix + line + "\n")
                self.assertEqual(self.run_script()["status"], expected)

    def test_second_run_reports_already_and_changes_nothing(self) -> None:
        self.add_uv()
        self.assert_ready(self.run_script())
        before = tree(self.env)
        builds = len([call for call in self.uv_calls() if call.startswith("uv venv --no-config")])
        values = self.run_script()
        self.assertEqual(values["status"], "already", values)
        self.assertEqual(values["python_exec"], str(self.env / "bin" / "python"))
        self.assertEqual(values["pyxcore_version"], PYXCORE)
        self.assertEqual(tree(self.env), before)
        # The stand-in uv was never asked to build again.
        self.assertEqual(builds, len([call for call in self.uv_calls()
                                      if call.startswith("uv venv --no-config")]))
        self.assertEqual(self.uv_calls()[-1].split(" |")[0], "uv --version")
        # Each run appends its own header to the log.
        log = (self.home / "setup.log").read_text(encoding="utf-8")
        self.assertEqual(log.count("==== stdata360 setup, "), 2)

    def test_environment_without_ready_file_is_rebuilt(self) -> None:
        self.add_uv()
        self.existing_env(GOOD_ANSWER, ready=False)
        values = self.run_script()
        self.assert_ready(values)
        self.assertTrue(any(call.startswith("uv venv --no-config") for call in self.uv_calls()))

    def test_other_version_is_rebuilt(self) -> None:
        self.add_uv()
        self.existing_env(f"3.13.14 {MACHINE} 0.7.0 {ARCHIVE}", ready=True)
        self.assert_ready(self.run_script())
        self.assertTrue(any(call.startswith("uv venv --no-config") for call in self.uv_calls()))

    def test_other_address_is_rebuilt(self) -> None:
        self.add_uv()
        self.existing_env(f"3.13.14 {MACHINE} {PYXCORE} https://example.org/py-xcore.zip",
                          ready=True)
        self.assert_ready(self.run_script())
        self.assertTrue(any(call.startswith("uv venv --no-config") for call in self.uv_calls()))

    def test_other_python_version_is_rebuilt(self) -> None:
        self.add_uv()
        self.existing_env(f"3.12.9 {MACHINE} {PYXCORE} {ARCHIVE}", ready=True)
        self.assert_ready(self.run_script())
        self.assertTrue(any(call.startswith("uv venv --no-config") for call in self.uv_calls()))

    def test_other_chip_type_is_rebuilt(self) -> None:
        self.add_uv()
        self.existing_env(f"3.13.14 {OTHER_MACHINE} {PYXCORE} {ARCHIVE}", ready=True)
        self.assert_ready(self.run_script())
        self.assertTrue(any(call.startswith(f"uv venv --no-config --managed-python --python "
                                            f"{UV_REQUEST}") for call in self.uv_calls()))

    def test_ready_file_with_a_python_that_cannot_answer_is_rebuilt(self) -> None:
        self.add_uv()
        self.existing_env("", ready=True)
        self.assert_ready(self.run_script())
        self.assertTrue(any(call.startswith("uv venv --no-config") for call in self.uv_calls()))

    def test_interrupted_build_is_rebuilt(self) -> None:
        # uv made the environment, then the run stopped: pyvenv.cfg, no ready file.
        self.add_uv()
        self.env.mkdir(parents=True)
        (self.env / "pyvenv.cfg").write_text("home = /x\n", encoding="utf-8")
        (self.env / "half.txt").write_text("half\n", encoding="utf-8")
        self.assert_ready(self.run_script())
        self.assertFalse((self.env / "half.txt").exists())

    def test_empty_environment_folder_is_used(self) -> None:
        self.add_uv()
        self.env.mkdir(parents=True)
        self.assert_ready(self.run_script())

    def test_linked_environment_folder_is_removed_without_its_target(self) -> None:
        self.add_uv()
        target = self.root / "somebody else's environment"
        (target / "bin").mkdir(parents=True)
        (target / "canary.txt").write_text("still here\n", encoding="utf-8")
        self.home.mkdir()
        self.env.symlink_to(target, target_is_directory=True)
        self.assert_ready(self.run_script())
        self.assertFalse(self.env.is_symlink())
        self.assertEqual((target / "canary.txt").read_text(encoding="utf-8"), "still here\n")
        self.assertEqual(sorted(path.name for path in target.iterdir()), ["bin", "canary.txt"])


class FailureTests(SetupScriptCase):
    def test_failed_verification_leaves_no_ready_file(self) -> None:
        self.add_uv()
        self.extra_env["STANDIN_BUILD_ANSWER"] = f"3.13.14 {MACHINE} 0.7.0 {ARCHIVE}"
        self.assert_failed(self.run_script(), "failed", "verify")

    def test_py_xcore_that_does_not_load_fails_at_verify(self) -> None:
        self.add_uv()
        self.extra_env["STANDIN_BUILD_ANSWER"] = ""
        self.assert_failed(self.run_script(), "failed", "verify")

    def test_failed_environment_step(self) -> None:
        self.add_uv()
        self.extra_env["STANDIN_FAIL"] = "venv"
        self.assert_failed(self.run_script(), "failed", "python")

    def test_failed_install_step(self) -> None:
        self.add_uv()
        self.extra_env["STANDIN_FAIL"] = "pip"
        self.assert_failed(self.run_script(), "failed", "pyxcore")

    def test_failed_rebuild_removes_the_old_ready_file(self) -> None:
        # An old, complete environment of another version: the rebuild fails,
        # so no ready file may remain from the old one.
        self.add_uv()
        self.existing_env(f"3.13.14 {MACHINE} 0.7.0 {ARCHIVE}", ready=True)
        self.extra_env["STANDIN_FAIL"] = "pip"
        self.assert_failed(self.run_script(), "failed", "pyxcore")

    def test_empty_argument_is_refused(self) -> None:
        self.add_uv()
        full = [str(self.status), str(self.home), PYTHON, ARCHIVE, PYXCORE,
                self.missing_installer(), CONSTRAINTS]
        for position in range(1, len(full)):
            with self.subTest(position=position):
                arguments = list(full)
                arguments[position] = ""
                values = self.run_script(*arguments)
                self.assertEqual((values["status"], values["step"]), ("failed", "arguments"))
                self.assertEqual(self.uv_calls(), [])
        self.assertFalse(self.home.exists())

    def test_wrong_number_of_arguments_is_refused(self) -> None:
        self.add_uv()
        values = self.run_script(str(self.status), str(self.home), PYTHON, ARCHIVE, PYXCORE,
                                 self.missing_installer())
        self.assertEqual((values["status"], values["step"]), ("failed", "arguments"))
        self.assertEqual(self.uv_calls(), [])

    def test_empty_status_file_argument_writes_nothing(self) -> None:
        self.add_uv()
        values = self.run_script("", str(self.home), PYTHON, ARCHIVE, PYXCORE,
                                 self.missing_installer())
        self.assertEqual(values, {})
        self.assertFalse(self.home.exists())

    def test_relative_or_tilde_folder_is_refused(self) -> None:
        self.add_uv()
        for home in ("relative/stdata", "~/stdata", "./stdata"):
            with self.subTest(home=home):
                values = self.run_script(str(self.status), home, PYTHON, ARCHIVE, PYXCORE,
                                         self.missing_installer(), CONSTRAINTS)
                self.assertEqual((values["status"], values["step"]), ("failed", "arguments"))
        self.assertEqual(self.uv_calls(), [])
        self.assertEqual(sorted(path.name for path in self.root.iterdir()),
                         ["bin", "user home"])

    def test_other_system_is_refused(self) -> None:
        self.add_uv()
        write_program(self.bin / "uname", "#!/bin/sh\necho Linux\n")
        values = self.run_script()
        self.assertEqual((values["status"], values["step"]), ("unsupported_system", "system"))
        self.assertFalse(self.env.exists())
        self.assertEqual(self.uv_calls(), [])


class OwnFoldersTests(SetupScriptCase):
    """Setup deletes only what it made, and one setup runs at a time."""

    def assert_refused(self, values: dict[str, str], step: str) -> None:
        self.assertEqual((values["status"], values["step"]), ("failed", step), values)
        self.assertEqual(values["python_exec"], "")
        self.assertFalse(any(call.startswith("uv venv --no-config") for call in self.uv_calls()))

    def test_users_own_cache_folder_is_kept(self) -> None:
        self.add_uv()
        (self.home / "cache").mkdir(parents=True)
        (self.home / "cache" / "data.csv").write_text("keep\n", encoding="utf-8")
        self.assert_refused(self.run_script(), "not_ours")
        self.assertEqual((self.home / "cache" / "data.csv").read_text(encoding="utf-8"), "keep\n")
        self.assertFalse((self.home / "setup.lock").exists())
        self.assertIn("was not made by setup",
                      (self.home / "setup.log").read_text(encoding="utf-8"))

    def test_users_own_python_folder_is_kept(self) -> None:
        self.add_uv()
        self.env.mkdir(parents=True)
        (self.env / "analysis.py").write_text("print(1)\n", encoding="utf-8")
        self.assert_refused(self.run_script(), "not_ours")
        self.assertEqual(sorted(path.name for path in self.env.iterdir()), ["analysis.py"])
        self.assertFalse((self.home / "cache").exists())

    def test_python_that_is_a_file_is_kept(self) -> None:
        self.add_uv()
        self.home.mkdir()
        self.env.write_text("a file\n", encoding="utf-8")
        self.assert_refused(self.run_script(), "not_ours")
        self.assertEqual(self.env.read_text(encoding="utf-8"), "a file\n")

    def test_second_setup_at_the_same_time_is_refused(self) -> None:
        # Another setup is running: its lock and its cache are left alone.
        self.add_uv()
        (self.home / "setup.lock").mkdir(parents=True)
        (self.home / "cache").mkdir()
        (self.home / "cache" / "stdata360-cache").write_text("", encoding="utf-8")
        (self.home / "cache" / "in-use").write_text("", encoding="utf-8")
        self.assert_refused(self.run_script(), "busy")
        self.assertTrue((self.home / "setup.lock").is_dir())
        self.assertTrue((self.home / "cache" / "in-use").exists())
        self.assertEqual(self.uv_calls(), [])

    def test_lock_is_removed_after_a_failure(self) -> None:
        self.add_uv()
        self.extra_env["STANDIN_FAIL"] = "pip"
        self.assert_failed(self.run_script(), "failed", "pyxcore")
        self.assertFalse((self.home / "setup.lock").exists())

    def test_cache_is_removed_before_the_final_check(self) -> None:
        # uv may link files into its cache. The check runs on the Python as it
        # stays, after the cache is gone.
        script = SCRIPT.read_text(encoding="utf-8")
        body = script.split("# ---- Build ----", 1)[1]
        self.assertLess(body.index("remove_cache"), body.index("describe "))


class ScriptTextTests(unittest.TestCase):
    """The script's own text, and its copy inside the ado-file (R14)."""

    def setUp(self) -> None:
        self.script = SCRIPT.read_text(encoding="utf-8")
        self.command = COMMAND_FILE.read_text(encoding="utf-8")

    def test_ado_copy_equals_the_reference_copy(self) -> None:
        self.assertEqual(setup_script_copy.script_from_ado(self.command), self.script)

    def test_a_changed_character_in_the_ado_copy_is_detected(self) -> None:
        changed = self.command.replace('rm -rf -- "\\$env"', 'rm -rf -- "\\$env/"', 1)
        self.assertNotEqual(changed, self.command)
        self.assertNotEqual(setup_script_copy.script_from_ado(changed), self.script)

    def test_an_unprotected_dollar_sign_in_the_ado_copy_is_detected(self) -> None:
        changed = self.command.replace("\\$home/uv/uv", "$home/uv/uv", 1)
        self.assertNotEqual(changed, self.command)
        lines = changed.split("\n")
        begin, end = setup_script_copy.block_bounds(lines)
        self.assertTrue(any(re.search(r"(?<!\\)\$", line) for line in lines[begin + 1:end]))
        unprotected = [line for line in self.command.split("\n")[begin + 1:end]
                       if re.search(r"(?<!\\)\$", line)]
        self.assertEqual(unprotected, [])

    def test_script_holds_nothing_stata_would_read_as_its_own_syntax(self) -> None:
        self.assertEqual(setup_script_copy.forbidden_in_script(self.script), [])

    def test_script_never_edits_profiles_or_settings(self) -> None:
        for word in ("permanently", ".zshrc", ".bashrc", ".bash_profile", ".profile",
                     "profile.do", "sudo"):
            self.assertNotIn(word, self.script)

    def test_environment_folder_is_removed_without_a_trailing_slash(self) -> None:
        removals = re.findall(r"rm -rf -- (\S+)", self.script)
        self.assertIn('"$env"', removals)
        for target in removals:
            self.assertFalse(target.rstrip('"').endswith("/"), target)

    def test_ready_file_is_written_last(self) -> None:
        body = self.script.split("# ---- Build ----", 1)[1]
        writes = [line for line in body.splitlines() if '> "$ready"' in line]
        self.assertEqual(len(writes), 1)
        after = body.split(writes[0], 1)[1].strip().splitlines()
        self.assertEqual(after, ["finish ready"])

    def test_only_the_allowed_addresses_appear(self) -> None:
        # C1: Data360 is contacted only by py-xcore. Setup contacts only uv's
        # installer site, uv's Python downloads, PyPI, the zip and its version list;
        # the last four are reached through uv and the given address.
        allowed = {
            "https://astral.sh/uv/install.sh",
            ARCHIVE, CONSTRAINTS,
            "https://github.com/tonyfujs/py-xcore",
            "https://idpms-qa.worldbank.org/disseminate/sdmx",
        }
        code = "\n".join(line for line in self.command.splitlines()
                         if not line.strip().startswith("//"))
        found = set(re.findall(r"https?://[^\s\"'`]+", code + self.script))
        self.assertLessEqual(found, allowed)
        self.assertNotIn("http://", self.script)


class SettingsTests(unittest.TestCase):
    def test_setup_settings_hold_the_planned_values(self) -> None:
        command = COMMAND_FILE.read_text(encoding="utf-8")
        settings = dict(re.findall(r'^\s*return local (\w+) "([^"]*)"$', command, re.MULTILINE))
        self.assertEqual(settings["pyxcore_archive"], ARCHIVE)
        self.assertEqual(settings["pyxcore_constraints"], CONSTRAINTS)
        self.assertEqual(settings["private_python"], PYTHON)
        self.assertEqual(settings["home_default"], ".local/share/stdata360")
        self.assertEqual(settings["uv_installer"], "https://astral.sh/uv/install.sh")
        self.assertEqual(settings["ready_file"], "stdata360-ready")
        self.assertEqual((settings["python_min"], settings["python_max"]), ("3.11", "3.14"))
        self.assertEqual(settings["python_tested"], "3.13")


if __name__ == "__main__":
    unittest.main()
