"""The outside checks. Skipped unless `uv sync --group check` has been run."""

import pytest

from assetpipe import checks, outputs


@pytest.fixture(scope="module")
def out_dir(con, tmp_path_factory):
    path = tmp_path_factory.mktemp("out")
    outputs.write_outputs(con, path)
    return path


def test_oasis_validator_accepts_every_file(out_dir):
    pytest.importorskip("ods_tools")
    results = [checks.check_oed_file(p) for p in sorted((out_dir / "oed").glob("*.csv"))]
    assert len(results) == 4 and all(ok for _, ok, _ in results), results


def test_oasis_validator_rejects_a_broken_file(out_dir, tmp_path):
    pytest.importorskip("ods_tools")
    lines = (out_dir / "oed" / "curated_location.csv").read_text().splitlines()
    bad = tmp_path / "bad_location.csv"
    bad.write_text("\n".join([lines[0], lines[1].replace(",NL,", ",ZZ,")]) + "\n")
    _, ok, message = checks.check_oed_file(bad)
    assert ok is False, message


def test_physrisk_builds_an_asset_per_row(out_dir, con):
    pytest.importorskip("physrisk")
    _, ok, message = checks.check_physrisk(out_dir / "physrisk_assets.json")
    n = con.execute("SELECT count(*) FROM curated").fetchall()[0][0]
    assert ok and message.startswith(f"{n} assets built"), message
