"""Run the installed handoff with a guarded client in a fresh Python."""

import importlib.util
import json
import re
import socket
import sys
import zlib
from pathlib import Path

SOURCES = {
    "unknown": ("0.9.0", "", ""),
    "commit": ("0.9.0", "0" * 40, ""),
    "archive": ("0.9.0", "", "https://example.org/{bf:source}/py-xcore-0.9.0.zip"),
    "tested_commit": ("0.9.0", "0c43e68c18578df5fde3b866a4aa9dc46110d86b", ""),
    "get_untested": ("0.7.0", "abc", ""),
    "untested": ("0.7.0", "abc", ""),
}


RESULT_EDITS = {
    "wrong_order": ("name_1=agency\ntype_1=str1\nname_2=dataflow",
                    "name_1=dataflow\ntype_1=str1\nname_2=agency"),
    "wrong_kind": ("type_1=str1", "type_1=double"),
    "wrong_number": ("type_3=double", "type_3=float"),
    "copy_type": ("type_1=str1", "type_1=str2"),
    "bad_type": ("type_3=double", "type_3=long"),
    "bad_width": ("type_1=str3", "type_1=str2046"),
    "bad_measure": ("text_measures=", "text_measures=UNKNOWN"),
    "numeric_measure": ("text_measures=", "text_measures=OBS_VALUE"),
    "repeated_measure": ("text_measures=", "text_measures=REF_AREA REF_AREA"),
    "unordered_measures": ("text_measures=", "text_measures=OBS_STATUS REF_AREA"),
    "missing_note": ("text_measures=", "text_measures=REF_AREA"),
    "extra_note": ("text_measures=", "text_measures=REF_AREA"),
    "extra_column": ("type_1=", "type_9=str1\ntype_1="),
    "repeated_column": ("name_2=TIME_PERIOD", "name_2=REF_AREA"),
    "bad_status": ("status=ok", "status=maybe"),
    "bad_failure": ("status=ok\nfailure=", "status=error\nfailure=unknown"),
    "unknown_key": ("status=ok", "status=ok\nextra=unexpected"),
    "repeated_key": ("status=ok", "status=ok\nstatus=ok"),
    "ok_failure": ("failure=", "failure=download_failed"),
    "error_empty": ("status=ok", "status=error"),
}


def guard(record):
    def refuse(*args, **kwargs):
        record["network"] += 1
        raise OSError("Offline pilot blocked a connection")

    socket.getaddrinfo = socket.create_connection = refuse
    socket.socket.connect = socket.socket.connect_ex = socket.socket.sendto = refuse

    import py_xcore

    def counted(original):
        def create(self, *args, **kwargs):
            record["real"] += 1
            return original(self, *args, **kwargs)
        return create

    for client in {py_xcore.XcoreClient, py_xcore.SdmxClient}:
        if "__init__" in vars(client):
            client.__init__ = counted(client.__init__)


def prove_guard():
    record = {"network": 0, "real": 0}
    guard(record)
    import py_xcore

    py_xcore.XcoreClient("http://localhost").close()
    try:
        socket.create_connection(("localhost", 9))
    except OSError as error:
        assert str(error) == "Offline pilot blocked a connection"
    else:
        raise AssertionError("Connection succeeded")
    assert record["network"] == 1 and record["real"] > 0
    print("PASS: client counted and deliberate connection blocked")


def run(script, argv):
    work = Path.cwd()
    record = {"network": 0, "real": 0, "mode": argv[0], "script": script}
    stub = None
    try:
        guard(record)
        assert sys.flags.safe_path and sys.flags.ignore_environment
        assert sys.flags.dont_write_bytecode and sys.flags.utf8_mode
        assert Path(script).samefile(work / "plus/py/stdata360_handoff.py")
        pending = work / "next.txt"
        scenario = pending.read_text(encoding="utf-8").strip()
        pending.unlink()
        record["scenario"] = scenario
        sys.path.insert(0, str(Path(__file__).parent))
        import pilot_stubs
        sys.path.pop(0)
        spec = importlib.util.spec_from_file_location("stdata360_handoff", script)
        handoff = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = handoff
        spec.loader.exec_module(handoff)
        stub = pilot_stubs.StubLibrary()
        if scenario.startswith(("datasets:", "describe:", "dialog:", "choose:", "download:")):
            # Record the original options before the handoff reads or normalizes them.
            record["options"] = Path(argv[1]).read_bytes().decode().split("\0")[8:]
            scenario = scenario.split(":")[1]
            stub.scenario = "dialog" if scenario == "damaged" else scenario
            if scenario == "untested":
                handoff.read_pyxcore_install = lambda: SOURCES["untested"]
        elif scenario in SOURCES:
            handoff.read_pyxcore_install = lambda: SOURCES[scenario]
        elif scenario not in RESULT_EDITS and scenario not in (
                "check", "bad_filters", "damaged", "short_row", "short_column", "no_result",
                "wrong_width", "numeric", "wrong_name", "wrong_float", "wrong_year", "log_text"):
            stub.reset(scenario)
        handoff.make_client = stub.factory
        try:
            handoff.main(argv)
        except KeyboardInterrupt:
            record["interrupted"] = True
            raise
        except (ValueError, KeyError) as error:
            record["exception"] = repr(error)
            raise
        result, data = Path(argv[2]), Path(argv[4])
        if scenario.startswith("omit_"):
            key = scenario.removeprefix("omit_") + "="
            lines = result.read_text().splitlines(keepends=True)
            assert sum(line.startswith(key) for line in lines) == 1
            result.write_text("".join(line for line in lines if not line.startswith(key)))
        elif scenario in ("short_message", "extra_message"):
            message = Path(argv[3])
            lines = message.read_bytes().splitlines(keepends=True)
            assert len(lines) > 1
            message.write_bytes(b"".join(lines[:-1] if scenario == "short_message"
                                         else lines + [b"extra\n"]))
        elif scenario == "corrupt":
            message = Path(argv[3])
            original = message.read_bytes()
            assert b"$S_DATE" in original
            message.write_bytes(original.replace(b"$S_DATE", b"$X_DATE"))
        elif scenario == "crlf":
            # Stata drops the added bytes, so each line and the checksum still look right.
            message = Path(argv[3])
            message.write_bytes(message.read_bytes().replace(b"\n", b"\r\n"))
        elif scenario.startswith("differ_"):
            # A well-formed reply, with a right checksum, about another request.
            key = scenario.removeprefix("differ_")
            message = Path(argv[3])
            *lines, last = message.read_bytes().decode().splitlines(keepends=True)
            assert last.startswith("end\t")
            matches = [i for i, line in enumerate(lines) if line.startswith(key + "\t")]
            assert len(matches) == 1
            other = dict(rows="9", filters="AREA=99", agency="B", dataflow="G", start="2001",
                         end="2019", command="stdata360 get, agency(A) dataflow(F) filters(FREQ=X)")
            changed = f"{key}\t{other[key]}\n"
            assert lines[matches[0]] != changed
            lines[matches[0]] = changed
            raw = "".join(lines).encode()
            message.write_bytes(raw + f"end\t{zlib.adler32(raw)}\n".encode())
        elif scenario == "bad_rows":
            text = result.read_text(encoding="utf-8")
            changed, count = re.subn(r"(?m)^rows=\d+$", "rows=many", text)
            assert count == 1
            result.write_text(changed, encoding="utf-8")
        elif scenario == "damaged":
            data.write_bytes(b"damaged Stata file")
        elif scenario in ("short_row", "short_column"):
            import pandas as pd
            table = pd.read_stata(data)
            short = table.iloc[:-1] if scenario == "short_row" else table.iloc[:, :-1]
            short.to_stata(data, write_index=False, version=118)
        elif scenario == "no_result":
            result.unlink()
            print("discarded line\nline two\nline three\nline four\nline five\nlast line")
        elif scenario == "log_text":
            result.unlink()
            print("literal {bf:words} " + chr(34) + chr(39) + " end")
        elif scenario in RESULT_EDITS:
            text = result.read_text(encoding="utf-8")
            original, changed = RESULT_EDITS[scenario]
            assert text.count(original) == 1
            result.write_text(text.replace(original, changed), encoding="utf-8")
            if original == "text_measures=":
                # Supply the matching number of lines. A missing note must
                # not mask a failure to reject a malformed list of names.
                names = changed.partition("=")[2].split()
                if scenario == "missing_note":
                    names = []
                elif scenario == "extra_note":
                    names.append("EXTRA")
                Path(argv[3]).write_text("".join(f"Note: {name} stayed text.\n" for name in names),
                                         encoding="utf-8")
        elif scenario in ("wrong_width", "numeric", "wrong_name", "wrong_float", "wrong_year"):
            import pandas as pd
            table = pd.read_stata(data)
            if scenario == "wrong_width":
                table["v1"] = "wide"
            elif scenario == "wrong_float":
                table["v3"] = table["v3"].astype("float32")
            elif scenario == "wrong_year":
                table["v2"] = table["v2"].astype("float64")
            elif scenario == "numeric":
                table["v1"] = pd.Series([1, 2, 3], dtype="int32")
            else:
                table.rename(columns={"v1": "other"}, inplace=True)
            table.to_stata(data, write_index=False, version=118)
        record["complete"] = True
    finally:
        if stub is not None:
            record.update(factory=stub.factory_calls, requests=stub.requests, closed=stub.closed)
        with (work / "calls.jsonl").open("a", encoding="utf-8") as stream:
            print(json.dumps(record), file=stream)


if __name__ == "__main__":
    if sys.argv[1:] == ["--prove-guard"]:
        prove_guard()
    else:
        run(sys.argv[1], sys.argv[2:])
