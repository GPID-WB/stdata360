"""Read actual Stata logs. No imports from the package being tested."""

import json
import re
from pathlib import Path


LINK = re.compile(r'\{stata "([^"\n]+)":([^}\n]+)\}')


class Screen:
    def __init__(self, tag, rows):
        self.text = Path(tag + ".txt").read_text(encoding="utf-8")
        markup = Path(tag + ".smcl").read_text(encoding="utf-8")
        assert "{stata" not in self.text, self.text
        self.links = LINK.findall(markup)
        assert len(self.links) == markup.count('{stata "'), markup
        for line in markup.splitlines():
            links = LINK.findall(line)
            assert sum(len(cmd.encode()) + 10 for cmd, _ in links) <= 750, line
            for cmd, label in links:
                assert len(cmd.encode()) <= 253 and "<code>" not in cmd, cmd
                assert cmd.startswith(("stdata360 choose,", "stdata360 describe,",
                                       "stdata360 get,")), cmd
                assert cmd.startswith("stdata360 get,") == (label == "Download"), cmd
        if rows == "list":
            return
        if rows == ".":
            assert "This selection has" not in self.text and "Download" not in self.labels
            return
        n = int(rows)
        summary = f"This selection has {n:,} {'row' if n == 1 else 'rows'}."
        assert summary in self.text, (tag, summary)
        if 0 < n <= 200000 and "Use the command below to download" not in self.text:
            assert self.labels.count("Download") == 1
            assert summary + "  Download" in self.text
        else:
            assert "Download" not in self.labels

    @property
    def labels(self):
        return [label for _, label in self.links]

    def follow(self, label, expected, index=1):
        """Check the link before executing even a single character from a log."""
        choices = [cmd for cmd, name in self.links if name == label]
        assert len(choices) >= index, (label, self.labels)
        target = choices[index - 1]
        assert target == expected, (label, target, expected)
        return target

    def copy(self, filename, expected, code=None, search=None):
        """Copy physical lines unchanged. Fill only the prompt the user would edit."""
        commands = re.findall(r"^stdata360 [^\n]*(?:\n    [^\n]+)*", self.text, re.M)
        matches = []
        for lines in commands:
            if code:
                lines = lines.replace("<code>", code)
            if search:
                lines = lines.replace("search(words)", f"search({search})")
            joined = re.sub(r" ///\n    ", " ", lines)
            if joined == expected:
                matches.append(lines)
        assert len(matches) == 1, (filename, expected, commands)
        Path(filename).write_text(matches[0] + "\n", encoding="utf-8")


def same_request():
    """The last two launches (a link and the copied do-file) must agree."""
    pair = Path("calls.jsonl").read_text(encoding="utf-8").splitlines()[-2:]
    first, second = map(json.loads, pair)
    for field in ("mode", "options", "requests"):
        assert first[field] == second[field], (field, first, second)


def live_step(screen, steps, index, filters, command):
    """Check every offered code, then take the next command from the actual link."""
    step = steps[index]
    if step["rows"] == ".":
        assert "Data360 does not say which codes hold data here." in screen.text
        assert not command and not filters and screen.labels == ["describe"]
        screen.copy("describe.do", screen.follow("describe", step["describe"]))
        return ""
    assert filters == step["filters"] and command == step["download"], (step, filters, command)
    controls = {"Back to all choices", "keep all of them", "change", "choose", "add another",
                "Start again", "Download", "describe", "remove"}
    offered = sorted(label for label in screen.labels if label not in controls)
    assert offered == step["expected"], (offered, step["expected"])
    if index + 1 == len(steps):
        assert 0 < step["rows"] <= 1000
        return screen.follow("Download", step["download"])
    return screen.follow(step["label"], steps[index + 1]["command"])


def verify_frame(step):
    from sfi import Frame

    frame = Frame.connect("data360_1")
    assert frame.getObsTotal() == step["rows"]
    for name, expected in step["codes"].items():
        column = frame.getVarIndex(name)
        observed = {frame.getAt(column, i) for i in range(frame.getObsTotal())}
        assert observed == set(expected), (name, observed, expected)
    if "years" in step:
        year = frame.getVarIndex("TIME_PERIOD")
        area = frame.getVarIndex("REF_AREA")
        sex = frame.getVarIndex("SEX")
        observed = {(frame.getAt(area, i), frame.getAt(sex, i), frame.getAt(year, i))
                    for i in range(frame.getObsTotal())}
        expected = {(a, s, y) for a in step["codes"]["REF_AREA"]
                    for s in step["codes"]["SEX"] for y in step["years"]}
        assert observed == expected and len(observed) == step["rows"], (observed, expected)
