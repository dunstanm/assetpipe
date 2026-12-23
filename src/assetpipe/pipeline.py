"""Run the SQL files in order.

All the logic is in `sql/`. This module only opens a DuckDB database, runs
each file, repeats the one statement that has to be repeated, and stops with
a clear message if a check fails.
"""

from __future__ import annotations

import os
from contextlib import contextmanager
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parents[2]

# The pipeline, in order. A tuple means "run this file until it adds no rows
# to the named table".
STEPS: list[str | tuple[str, str]] = [
    "00_settings.sql",
    "01_macros.sql",
    "02_reference_tables.sql",
    "onboard/vendor_a.sql",
    "onboard/vendor_b.sql",
    "onboard/overture.sql",
    "10_records.sql",
    "20_link.sql",
    "30_match_candidates.sql",
    ("31_match_round.sql", "matched"),
    "32_pairs.sql",
    "40_curate.sql",
    "50_oed.sql",
    "51_validate.sql",
    "60_physrisk.sql",
]

MAX_ROUNDS = 10_000  # a guard only; each round settles at least one record


class PipelineError(RuntimeError):
    """A check in the pipeline failed. The message says which rows."""


@contextmanager
def _in_dir(path: Path):
    """The SQL uses paths relative to the repo root, so run from there."""
    before = Path.cwd()
    os.chdir(path)
    try:
        yield
    finally:
        os.chdir(before)


def _count(con: duckdb.DuckDBPyConnection, table: str) -> int:
    return con.execute(f"SELECT count(*) FROM {table}").fetchall()[0][0]


def _stop_if_rows(con: duckdb.DuckDBPyConnection, table: str, what: str) -> None:
    rows = con.execute(f"SELECT * FROM {table} LIMIT 20").fetchall()
    if rows:
        lines = "\n".join("  " + " | ".join("" if v is None else str(v) for v in row) for row in rows)
        raise PipelineError(f"{what} ({_count(con, table)} rows in table `{table}`):\n{lines}")


def run(db_path: str | Path = ":memory:", root: Path = ROOT, sql_dir: Path | None = None,
        steps: list | None = None) -> duckdb.DuckDBPyConnection:
    """Run every step and return the open database connection."""
    sql_dir = sql_dir or root / "sql"
    if str(db_path) != ":memory:":
        Path(db_path).unlink(missing_ok=True)  # always a fresh database, so a run never mixes with the last
    con = duckdb.connect(str(db_path))
    with _in_dir(root):
        for step in steps or STEPS:
            name, until_stable = step if isinstance(step, tuple) else (step, None)
            sql = (sql_dir / name).read_text()
            if until_stable is None:
                con.execute(sql)
            else:
                for _ in range(MAX_ROUNDS):
                    before = _count(con, until_stable)
                    con.execute(sql)
                    if _count(con, until_stable) == before:
                        break
                else:
                    raise PipelineError(f"{name} did not settle after {MAX_ROUNDS} rounds")
            if name == "10_records.sql":
                _stop_if_rows(con, "input_errors", "A source file cannot be used")
            if name == "40_curate.sql":
                _stop_if_rows(con, "curate_errors", "Curation found a record in more than one matched pair")
            if name == "51_validate.sql":
                _stop_if_rows(con, "oed_problems", "The output breaks the Open Exposure Data specification")
    return con
