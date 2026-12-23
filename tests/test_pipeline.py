"""The pipeline on the sample data. Numbers asserted here are floors, so a
change that makes results worse fails, and one that makes them better does not."""

from assetpipe import outputs, pipeline


def rows(con, sql):
    return con.execute(sql).fetchall()


def test_every_source_is_onboarded(con):
    assert dict(rows(con, "SELECT PortNumber, count(*) FROM loc GROUP BY 1")) == {
        "vendor_a": 241, "vendor_b": 245, "overture": 3033}


def test_unmapped_type_words_become_oed_unknown(con):
    assert rows(con, "SELECT count(*) FROM loc WHERE OccupancyCode IS NULL") == [(0,)]
    assert rows(con, """SELECT count(*) FROM loc WHERE PortNumber = 'vendor_a'
                        AND OrgOccupancyCode IS NULL AND OccupancyCode <> 1000""") == [(0,)]


def test_links_respect_the_thresholds(con):
    assert rows(con, """SELECT count(*) FROM links, settings AS cfg WHERE link_type = 'place'
                        AND (score < cfg.link_accept - 1e-4 OR s_name < cfg.link_min_name - 1e-4
                             OR distance_m > cfg.link_radius_m)""") == [(0,)]
    assert rows(con, "SELECT count(*) FROM links") == [(486,)]  # one row per vendor record, linked or not


def test_a_record_is_matched_at_most_once(con):
    n, n_a, n_b = rows(con, "SELECT count(*), count(DISTINCT (port_a, loc_a)), count(DISTINCT (port_b, loc_b)) FROM matched")[0]
    assert n == n_a == n_b > 0


def test_repeated_rounds_equal_best_first_loop(con):
    """The SQL rounds must give the same pairs as the plain loop they replace."""
    cands = rows(con, """SELECT loc_a, loc_b FROM match_candidates WHERE tier <= 2
                         ORDER BY tier, score DESC, distance_m, loc_a, loc_b""")
    used_a, used_b, expected = set(), set(), set()
    for a, b in cands:
        if a not in used_a and b not in used_b:
            used_a.add(a), used_b.add(b), expected.add((a, b))
    assert set(rows(con, "SELECT loc_a, loc_b FROM matched")) == expected


def test_gers_conflicts_are_never_matched_automatically(con):
    assert rows(con, "SELECT count(*) FROM pairs WHERE status = 'matched' AND gers_conflict") == [(0,)]


def test_review_suggestions_are_capped_for_unmatched_records(con):
    assert rows(con, """SELECT count(*) FROM (
                            SELECT p.loc_a FROM pairs AS p, settings AS cfg
                            WHERE p.status = 'review'
                              AND NOT EXISTS (SELECT 1 FROM matched AS m WHERE m.loc_a = p.loc_a)
                            GROUP BY p.loc_a, cfg.max_review_pairs HAVING count(*) > cfg.max_review_pairs)""") == [(0,)]


def test_every_vendor_record_lands_in_exactly_one_asset(con):
    assert rows(con, "SELECT count(*), count(DISTINCT (PortNumber, LocNumber)) FROM entity_members") == [(486, 486)]
    n_assets = rows(con, "SELECT count(*) FROM curated")[0][0]
    n_matched = rows(con, "SELECT count(*) FROM matched")[0][0]
    assert n_assets == 486 - n_matched
    assert rows(con, "SELECT max(n_sources) FROM curated") == [(2,)]


def test_review_pairs_are_not_merged(con):
    assert rows(con, """SELECT count(*) FROM pairs AS p
                        JOIN entity_members AS ea ON ea.PortNumber = p.port_a AND ea.LocNumber = p.loc_a
                        JOIN entity_members AS eb ON eb.PortNumber = p.port_b AND eb.LocNumber = p.loc_b
                        WHERE p.status = 'review' AND ea.entity_id = eb.entity_id""") == [(0,)]


def test_output_meets_the_oed_specification(con):
    assert rows(con, "SELECT * FROM oed_problems") == []
    assert rows(con, "SELECT max(length(LocName)) <= 20, max(length(LocNumber)) <= 20 FROM oed_all") == [(True, True)]
    # the full name survives the 20-character cut
    assert rows(con, "SELECT count(*) FROM oed_all WHERE LocName IS DISTINCT FROM left(LocUserDef2, 20)") == [(0,)]


def test_validation_catches_broken_output(con):
    con.execute("CREATE TABLE oed_all_good AS SELECT * FROM oed_all")
    try:
        con.execute("UPDATE oed_all SET OccupancyCode = 99999 WHERE PortNumber = 'curated' AND LocNumber = 'E000001'")
        con.execute("UPDATE oed_all SET CountryCode = NULL WHERE PortNumber = 'curated' AND LocNumber = 'E000002'")
        con.execute("UPDATE oed_all SET PostalCode = repeat('x', 21) WHERE PortNumber = 'curated' AND LocNumber = 'E000003'")
        con.execute("UPDATE oed_all SET LocPerilsCovered = 'AA1;NOPE' WHERE PortNumber = 'curated' AND LocNumber = 'E000004'")
        con.execute("ALTER TABLE oed_all ADD COLUMN MadeUpField VARCHAR")
        con.execute((pipeline.ROOT / "sql" / "51_validate.sql").read_text())
        problems = {p for (p,) in rows(con, "SELECT problem FROM oed_problems")}
        assert problems == {"not an OED occupancy code", "required field is empty in 1 rows",
                            "longer than 20 characters", "not an OED peril code", "not an OED location field"}
    finally:
        con.execute("CREATE OR REPLACE TABLE oed_all AS SELECT * FROM oed_all_good")
        con.execute("DROP TABLE oed_all_good")
        con.execute((pipeline.ROOT / "sql" / "51_validate.sql").read_text())
    assert rows(con, "SELECT count(*) FROM oed_problems") == [(0,)]


def test_physrisk_list_has_one_row_per_asset(con):
    assert rows(con, "SELECT count(*) FROM physrisk_assets") == rows(con, "SELECT count(*) FROM curated")
    assert rows(con, "SELECT count(*) FROM physrisk_assets WHERE id IS NULL OR latitude IS NULL OR occupancy_code IS NULL") == [(0,)]


def test_scores_against_the_answer_key(con):
    result = {measure: (value, out_of) for _, _, measure, value, out_of in rows(con, "SELECT * FROM evaluation")}
    value, out_of = result["place links carrying the correct GERS ID"]
    assert value == out_of                      # no wrong GERS ID
    value, out_of = result["matched pairs that are truly the same asset (precision)"]
    assert value == out_of                      # no wrong merge
    value, out_of = result["truly-same pairs that were matched (recall)"]
    assert value / out_of >= 0.80
    value, out_of = result["invented assets correctly left unlinked"]
    assert value == out_of


def test_duplicate_record_ids_stop_the_run(tmp_path):
    import pytest
    bad_sql = tmp_path / "sql"
    (bad_sql / "onboard").mkdir(parents=True)
    for path in (pipeline.ROOT / "sql").rglob("*.sql"):
        (bad_sql / path.relative_to(pipeline.ROOT / "sql")).write_text(path.read_text())
    extra = "\nINSERT INTO stg_vendor_a SELECT * FROM stg_vendor_a LIMIT 1;\n"
    (bad_sql / "onboard" / "vendor_a.sql").write_text((bad_sql / "onboard" / "vendor_a.sql").read_text() + extra)
    with pytest.raises(pipeline.PipelineError, match="duplicate LocNumber"):
        pipeline.run(sql_dir=bad_sql)


def test_report_and_files_are_written(con, tmp_path):
    written = outputs.write_outputs(con, tmp_path)
    assert {p.name for p in written} == {"vendor_a_location.csv", "vendor_b_location.csv", "overture_location.csv",
                                         "curated_location.csv", "links.csv", "pairs.csv", "quality.csv",
                                         "physrisk_assets.json"}
    header = (tmp_path / "oed" / "curated_location.csv").read_text().splitlines()[0].split(",")
    assert header[:3] == ["PortNumber", "AccNumber", "LocNumber"] and "OEDVersion" in header
    text = outputs.report(con, evaluated=True)
    assert "Against the answer key" in text and "generated" in text
