"""Run the installed handoff with a guarded client in a fresh Python."""

import importlib.util
import json
import socket
import sys
from pathlib import Path

SOURCES = {
    "unknown": ("0.9.0", "", ""),
    "commit": ("0.9.0", "0" * 40, ""),
    "archive": ("0.9.0", "", "https://example.org/py-xcore-0.9.0.zip"),
    "tested_commit": ("0.9.0", "0c43e68c18578df5fde3b866a4aa9dc46110d86b", ""),
    "get_untested": ("0.7.0", "abc", ""),
    "untested": ("0.7.0", "abc", ""),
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
        if scenario in SOURCES:
            handoff.read_pyxcore_install = lambda: SOURCES[scenario]
        elif scenario not in ("check", "damaged", "short_row", "short_column",
                              "bad_status", "bad_failure", "no_result"):
            stub.reset(scenario)
        handoff.make_client = stub.factory
        try:
            handoff.main(argv)
        except (ValueError, KeyError) as error:
            record["exception"] = repr(error)
            raise
        result, data = Path(argv[2]), Path(argv[4])
        if scenario == "damaged":
            data.write_bytes(b"damaged Stata file")
        elif scenario in ("short_row", "short_column"):
            import pandas as pd
            table = pd.read_stata(data)
            short = table.iloc[:-1] if scenario == "short_row" else table.iloc[:, :-1]
            short.to_stata(data, write_index=False, version=118)
        elif scenario == "no_result":
            result.unlink()
            print("discarded line\nline two\nline three\nline four\nline five\nlast line")
        elif scenario in ("bad_status", "bad_failure"):
            text = result.read_text(encoding="utf-8")
            if scenario == "bad_status":
                text = text.replace("status=ok", "status=maybe")
            else:
                text = text.replace("status=ok\nfailure=", "status=error\nfailure=unknown")
            result.write_text(text, encoding="utf-8")
        record["complete"] = True
    finally:
        if stub is not None:
            record.update(factory=stub.factory_calls, requests=stub.data_calls, closed=stub.closed)
        with (work / "calls.jsonl").open("a", encoding="utf-8") as stream:
            print(json.dumps(record), file=stream)


if __name__ == "__main__":
    if sys.argv[1:] == ["--prove-guard"]:
        prove_guard()
    else:
        run(sys.argv[1], sys.argv[2:])
