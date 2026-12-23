"""Write the result tables to files, and the report."""

from __future__ import annotations

import json
from pathlib import Path

import duckdb

from .pipeline import ROOT, _in_dir

BANNER = ("> The two vendor files are generated, with errors we chose. Results on them show the "
          "method works; they do not predict accuracy on real vendor files.")


def _rows(con: duckdb.DuckDBPyConnection, sql: str) -> list[tuple]:
    return con.execute(sql).fetchall()


def _to_csv(con: duckdb.DuckDBPyConnection, select: str, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    con.execute(f"COPY ({select}) TO '{path.as_posix()}' (HEADER, DELIMITER ',')")


def write_outputs(con: duckdb.DuckDBPyConnection, out_dir: Path) -> list[Path]:
    """One OED location file per source and one curated; plus the working tables."""
    written = []
    for (port,) in _rows(con, "SELECT DISTINCT PortNumber FROM oed_all ORDER BY 1"):
        path = out_dir / "oed" / f"{port}_location.csv"
        _to_csv(con, f"SELECT * FROM oed_all WHERE PortNumber = '{port}' ORDER BY LocNumber", path)
        written.append(path)
    for table, order in (("links", "PortNumber, LocNumber"), ("pairs", "status, score DESC, loc_a, loc_b"),
                         ("quality", "check_name, entity_id")):
        path = out_dir / f"{table}.csv"
        _to_csv(con, f"SELECT * FROM {table} ORDER BY {order}", path)
        written.append(path)
    cols = [d[0] for d in con.execute("SELECT * FROM physrisk_assets LIMIT 0").description]
    items = [dict(zip(cols, row)) for row in _rows(con, "SELECT * FROM physrisk_assets")]
    path = out_dir / "physrisk_assets.json"
    path.write_text(json.dumps({"items": items}, indent=1) + "\n")
    written.append(path)
    return written


def evaluate(con: duckdb.DuckDBPyConnection, root: Path = ROOT) -> bool:
    """Score against the answer key if there is one. Returns whether it ran."""
    if not (root / "data" / "truth" / "truth.csv").exists():
        return False
    with _in_dir(root):
        con.execute((root / "sql" / "70_evaluate.sql").read_text())
    return True


def _pct(value: int, out_of: int) -> str:
    return "n/a" if not out_of else f"{100 * value / out_of:.0f}%"


def report(con: duckdb.DuckDBPyConnection, evaluated: bool) -> str:
    lines = ["# assetpipe results", "", BANNER, "", "## What went in", "",
             "| Source | Role | Records | With a known occupancy code |", "|---|---|---|---|"]
    for source, role, n, known in _rows(con, """
            SELECT r.PortNumber, r.role, count(*), count(*) FILTER (WHERE r.OccupancyCode <> 1000)
            FROM records AS r JOIN sources AS s ON s.source = r.PortNumber
            GROUP BY r.PortNumber, r.role, s.priority ORDER BY s.priority"""):
        lines.append(f"| {source} | {role} | {n:,} | {known:,} |")

    lines += ["", "## Linked to an Overture place (GERS ID)", "", "| Source | Linked | Not linked |", "|---|---|---|"]
    for source, linked, total in _rows(con, """
            SELECT PortNumber, count(*) FILTER (WHERE link_type = 'place'), count(*)
            FROM links GROUP BY PortNumber ORDER BY PortNumber"""):
        lines.append(f"| {source} | {linked} ({_pct(linked, total)}) | {total - linked} |")

    lines += ["", "## Matched across vendors", "", "| Outcome | How | Pairs |", "|---|---|---|"]
    for status, method, n in _rows(con, "SELECT status, method, count(*) FROM pairs GROUP BY ALL ORDER BY status, method"):
        how = {"gers": "same GERS ID", "score": "name, distance and occupancy"}[method]
        lines.append(f"| {status} | {how} | {n} |")

    n_entities, n_merged = _rows(con, "SELECT count(*), count(*) FILTER (WHERE n_sources > 1) FROM curated")[0]
    lines += ["", "## Curated file", "",
              f"{n_entities} assets: {n_merged} found in both vendor files and merged, "
              f"{n_entities - n_merged} found in one only.", "", "| Data-quality flag | Assets |", "|---|---|"]
    for flag, n in _rows(con, """
            SELECT f, count(*) FROM (SELECT unnest(string_split(flags, ';')) AS f FROM curated)
            WHERE f <> '' GROUP BY f ORDER BY count(*) DESC, f"""):
        lines.append(f"| `{flag}` | {n} |")
    n_problems = _rows(con, "SELECT count(*) FROM oed_problems")[0][0]
    n_files = _rows(con, "SELECT count(DISTINCT PortNumber) FROM oed_all")[0][0]
    lines += ["", f"Checked against the Open Exposure Data 4.0.0 field list: {n_problems} problems in {n_files} files."]

    if evaluated:
        lines += ["", "## Against the answer key", "", "| Stage | Measure | Result |", "|---|---|---|"]
        for _, stage, measure, value, out_of in _rows(con, "SELECT * FROM evaluation ORDER BY n"):
            lines.append(f"| {stage} | {measure} | {value} of {out_of} ({_pct(value, out_of)}) |")
        lines += ["",
                  "How much this proves: the generated assets were drawn from Overture in the first place, and "
                  "none shares a name with a neighbour, so linking is easier here than on real data. Pairs that "
                  "were missed are those where one vendor gives only initials, or where a planted coordinate "
                  "error puts the two records more than 1 km apart."]
    return "\n".join(lines) + "\n"
