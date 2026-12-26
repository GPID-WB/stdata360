"""Independent, fresh references for pilot_list_live.do. Run only by list-live."""

import re
from pathlib import Path

import pandas as pd
from py_xcore import ServiceError, XcoreClient
from pysdmx.model import Codelist

from data360_reference import ENDPOINT


def write_table(stem, names, rows, numeric=()):
    """Save expected cells in source order for Stata's cf command."""
    assert rows, stem
    table = pd.DataFrame(rows, columns=names.split())
    for name in numeric:
        table[name] = table[name].astype("float64")
    table.to_stata(stem + ".dta", write_index=False, version=118)
    print(stem, len(rows), "rows")


def flows(client, agency):
    try:
        items = client.get_dataflows(agency) if agency else client.get_dataflows()
    except ServiceError as error:
        # The known failure is a successful HTTP response that cannot be read.
        # Stata must report this same error, including its address and detail.
        if agency or error.status_code != 200 or error.url != ENDPOINT + "/structure/dataflow":
            raise
        Path("global-error.txt").write_text(str(error), encoding="utf-8")
        print("All agencies:", type(error).__name__, error.status_code, error)
        return
    rows = [(getattr(f.agency, "id", f.agency), f.id, f.version, f.name or "") for f in items]
    assert not agency or all(row[0] == agency for row in rows)
    write_table(agency or "global", "agency dataflow version name", sorted(rows))


def complete(client, schema):
    """Start from the schema, never from the list of keys the service returned."""
    agency, flow = schema.agency, schema.id
    data = client.get_data(agency, flow, key="*")
    assert (data.structure.agency, data.structure.id, data.structure.version) == (
        agency, flow, schema.version)
    table = data.data
    answer = client.get_availability(agency, flow)
    assert answer.reference == ("urn:sdmx:org.sdmx.infomodel.datastructure.Dataflow="
                                f"{agency}:{flow}({schema.version})")
    assert answer.cube_region.is_included and answer.obs_count == len(table) > 0, (
        flow, answer.obs_count, len(table))
    print(agency, flow, "complete download and availability:", len(table), "rows")
    keys = answer.cube_region.key_values
    reported = {key.id: key for key in keys}
    dimensions = [item.id for item in schema.components.dimensions]
    assert len(keys) == len(reported) and set(dimensions) == set(reported), (dimensions, reported.keys())
    counts = {}
    for name in dimensions:
        assert re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", name), name
        assert table[name].notna().all(), name
        values = set(table[name].tolist())  # Includes rows with missing measures.
        entry = reported[name]
        if name == "TIME_PERIOD":
            assert all(re.fullmatch(r"[0-9]{4}", year) for year in values)
            first, last = min(values) + "-01-01", max(values) + "-12-31"
            start, end = entry.time_range.start_period, entry.time_range.end_period
            assert start.is_inclusive and end.is_inclusive
            assert (start.period.split("T")[0], end.period.split("T")[0]) == (first, last), (
                flow, entry.time_range, first, last)
            period = f"Period with data (TIME_PERIOD): from {first} through {last}."
            Path(flow + "-period.txt").write_text(period, encoding="utf-8")
            print(flow, period)
            continue
        active = {item.value for item in entry.values}
        assert values == active, (flow, name, "only in data", values - active,
                                  "only in availability", active - values)
        codes = schema.components[name].enumeration.codes
        labels = {item.id: item.name or "" for item in codes}
        rows = [(code, labels.get(code, ""), 1) for code in sorted(values)]
        write_table(flow + "-" + name, "code name has_data", rows, ["has_data"])
        counts[name] = len(values)
    assert "TIME_PERIOD" in dimensions and counts
    Path(flow + "-dimensions.txt").write_text(" ".join(counts), encoding="ascii")
    return counts


def structure(client, agency, flow):
    schema = client.get_schema(agency, flow)
    assert (schema.agency, schema.id) == (agency, flow)
    if flow == "DF_BREADY":
        try:
            client.get_availability(agency, flow)
        except ServiceError as error:
            assert error.status_code == 404 and f"/availability/dataflow/{agency}/{flow}/" in error.url
            print(flow, "structure present, availability returned 404")
        else:
            raise AssertionError("DF_BREADY now reports availability")
        counts = {}
    else:
        counts = complete(client, schema)
    rows = []
    for group in ("dimensions", "measures", "attributes"):
        for item in getattr(schema.components, group):
            listed = isinstance(item.enumeration, Codelist)
            total = len(item.enumeration.codes) if listed else None
            rows.append((item.id, item.name or "", group[:-1], listed and item.id != "TIME_PERIOD",
                         total, counts.get(item.id)))
    write_table(flow, "column name role in_filters codes codes_with_data", rows,
                ["in_filters", "codes", "codes_with_data"])


if __name__ == "__main__":
    with XcoreClient(ENDPOINT) as client:
        for owner in ("WB.DEC", "TN1", ""):
            flows(client, owner)
        for owner, dataset in (("TN1", "MILLED_RICE"), ("WB.DEC", "DF_WDI_LABOR"),
                               ("WB.DEC.IG", "DF_BREADY")):
            structure(client, owner, dataset)
