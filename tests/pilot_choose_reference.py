"""Fresh, independent py-xcore answers for one path of choose-live, outside Stata."""

import json
import re
import sys
import unicodedata
from pathlib import Path

from data360_reference import ENDPOINT


# The itinerary specifies what to click, independently of any Stata output.
# A letter changes the list, not the selection. Ask for a fresh count anyway.
POPULATION = "DF_WDI_POPULATION"
PAIR = "DF_WDI_POPULATION_pair"
PATHS = {
    POPULATION: ("WB.DEC", POPULATION, [("letter", "K"), ("REF_AREA", "KEN"),
                                      ("INDICATOR", "POP"), ("SEX", "_T"), ("AGE", "_T"),
                                      ("URBANIZATION", "_T")]),
    "DF_PIP": ("WB.DEC.DG", "DF_PIP", [("letter", "K"), ("REF_AREA", "KEN"),
                                      ("INDICATOR", "PV_PI_GINI")]),
    "MILLED_RICE": ("TN1", "MILLED_RICE", [("REF_AREA", "ASIKHM")]),
    PAIR: ("WB.DEC", POPULATION, [("keep", "SEX"), ("add", "REF_AREA"),
                                ("letter", "U"), ("REF_AREA", "USA")]),
    "DF_BREADY": ("WB.DEC.IG", "DF_BREADY", []),
}

# 74 planned requests before any retry by py-xcore. One schema per reference,
# three requests per screen (independent count, Stata schema and count), two
# more for each reopened list (add, then letter U), and two per download.
REQUEST_LIMIT = 74
screens = sum(len(path) + 1 for _, _, path in PATHS.values())
reopened = 2
downloads = len(PATHS) - 1
assert len(PATHS) + 3 * screens + 2 * reopened + 2 * downloads <= REQUEST_LIMIT


class ServiceChange(ValueError):
    """The service answered but this itinerary no longer fits its data."""

    exit_code = 3


def initial(name):
    letter = unicodedata.normalize("NFKD", (name or "").strip()).upper()[:1]
    return letter if letter and "A" <= letter <= "Z" else "other"


def offered(focus, active, letter):
    official = {item.id: item.name for item in focus.enumeration.codes}
    expected = []
    if len(active) > 40:
        initials = {code: initial(official.get(code)) for code in active}
        expected.extend(set(initials.values()))
        active = {c for c in active if initials[c] == letter or (not letter and c == "_T")}
    return sorted(expected + list(active.intersection(official)))


def itinerary(client, name):
    from py_xcore import ServiceError

    agency, flow, path = PATHS[name]
    schema = client.get_schema(agency, flow)
    if (schema.agency, schema.id) != (agency, flow):
        raise ServiceChange(f"Data360 returned {schema.agency}/{schema.id} instead of {agency}/{flow}.")
    dims = {item.id: item for item in schema.components.dimensions if item.id != "TIME_PERIOD"}
    dataset = f"agency({agency}) dataflow({flow})"
    chosen, attributes, dates, bounds = {}, {}, "", {}
    if name == PAIR:
        chosen = dict(REF_AREA=["KEN"], INDICATOR=["POP"], AGE=["_T"], URBANIZATION=["_T"],
                      UNIT_MEASURE=["PS"])
        attributes = {"OBS_STATUS": ["E"]}
        dates = " start(2015) end(2020)"
        bounds = dict(start_period="2015", end_period="2020")

    kept = adding = letter = ""
    steps = []
    for field, value in [*path, ("", "Download")]:
        selection = {**chosen, **attributes}
        filters = " ".join(f"{k}={' '.join(v)}" for k, v in selection.items())
        command = f"stdata360 choose, {dataset}"
        if filters:
            command += f" filters({filters})"
        command += dates
        if adding or letter:
            command += " column(REF_AREA)"
        if kept:
            command += f" keep({kept})"
        if letter:
            command += f" letter({letter})"
        if adding:
            command += " add"
        try:
            answer = client.get_availability(agency, flow, filters=selection or None, **bounds)
        except ServiceError as error:
            if (flow != "DF_BREADY" or error.status_code != 404
                    or f"/availability/dataflow/{agency}/{flow}/" not in error.url):
                raise
            print(flow, "availability not known (404)")
            return [dict(command=command, rows=".", describe=f"stdata360 describe, {dataset}")]
        if flow == "DF_BREADY":
            raise ServiceChange("Data360 now reports availability for DF_BREADY. "
                                "Choose a new dataset for the unknown-count check.")
        context = f"Data360 changed for {name} at {command}"
        if not answer.obs_count:
            raise ServiceChange(f"{context}. Expected rows, got {answer.obs_count}.")
        codes = {key.id: sorted(v.value for v in key.values)
                 for key in answer.cube_region.key_values if key.id != "TIME_PERIOD"}
        for key in dims:
            if not codes.get(key) or (key in chosen and codes[key] != sorted(chosen[key])):
                raise ServiceChange(f"{context}. Expected {key} codes {chosen.get(key, 'with data')}, "
                                    f"got {codes.get(key)}.")
        download_filters = [f"{key}={' '.join(codes[key])}" for key in dims
                            if key in chosen or (key != kept and len(codes[key]) == 1)]
        download_filters.extend(f"{k}={' '.join(v)}" for k, v in attributes.items())
        if not download_filters or not all(re.fullmatch(r"[A-Za-z0-9_.-]+=[A-Za-z0-9_. -]+", s)
                                           for s in download_filters):
            raise ServiceChange(f"{context}. Unexpected download filters {download_filters}.")
        download = f"stdata360 get, {dataset} filters({' '.join(download_filters)}){dates}"
        focus = adding or next((k for k in dims if k not in chosen and k != kept
                                and len(codes[k]) > 1), "")
        expected = []
        if focus:
            active = set(codes[focus])
            if adding:
                others = {k: v for k, v in selection.items() if k != adding}
                options = client.get_availability(agency, flow, filters=others, **bounds)
                active = {v.value for key in options.cube_region.key_values if key.id == adding
                          for v in key.values} - set(chosen[adding])
            expected = offered(dims[focus], active, letter)
        label = {"keep": "keep all of them", "add": "add another"}.get(field, value)
        print(name, filters, letter, answer.obs_count, "rows, next", label, flush=True)
        steps.append(dict(command=command, rows=answer.obs_count, filters=filters,
                          codes={**codes, **attributes}, download=download, label=label,
                          expected=expected))
        if field == "add":
            adding = value
        elif field:
            column = {"letter": "REF_AREA", "keep": value}.get(field, field)
            if focus != column or (field != "keep" and value not in expected):
                count = len(codes.get(column, []))
                raise ServiceChange(f"{context}. Expected {label} in {column}. "
                                    f"Data360 now reports {count} code(s) for this column. "
                                    f"Open column is {focus or 'none'}.")
            if field == "letter":
                letter = value
            elif field == "keep":
                kept = value
            else:
                chosen[field] = [*chosen.get(field, []), value]
                adding = letter = ""
    if steps[-1]["rows"] > 1000:
        raise ServiceChange(f"{context}. Download would exceed 1,000 rows.")
    if name == PAIR:
        steps[-1]["years"] = list(range(2015, 2021))
    return steps


if __name__ == "__main__":
    from py_xcore import XcoreClient

    name = sys.argv[1]
    try:
        with XcoreClient(ENDPOINT) as client:
            steps = itinerary(client, name)
    except ServiceChange as error:
        print(error, file=sys.stderr)
        sys.exit(ServiceChange.exit_code)
    Path(name + ".json").write_text(json.dumps(steps, indent=2), encoding="utf-8")
