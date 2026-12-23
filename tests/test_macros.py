import pytest


def one(con, sql, params=None):
    return con.execute(sql, params or []).fetchall()[0][0]


@pytest.mark.parametrize("raw, cleaned", [
    ("Vopak Terminal Botlek B.V.", "vopak terminal botlek"),
    ("Café Zürich N.V.", "cafe zurich"),
    ("GmbH Müller & Söhne", "muller sohne"),
    ("B.V.", "bv"),  # only a legal form: kept, so it is not silently blank
    (None, ""),
])
def test_clean_name(macros, raw, cleaned):
    assert one(macros, "SELECT clean_name(?::VARCHAR)", [raw]) == cleaned


@pytest.mark.parametrize("a, b, low, high", [
    ("vopak terminal botlek", "vopak botlek", 1.0, 1.0),      # one name inside the other
    ("rijnmond gas", "gas rijnmond", 1.0, 1.0),               # word order ignored
    ("donna food", "dona food", 0.85, 0.95),                  # a typo costs a little
    ("abc logistics", "xyz storage", 0.0, 0.3),               # unrelated
    ("", "shell", 0.0, 0.0),                                  # a blank name agrees with nothing
    ("epb", "euro piping", 0.0, 0.3),                         # initials are not recognised
])
def test_name_similarity(macros, a, b, low, high):
    score = one(macros, "SELECT name_similarity(?, ?)", [a, b])
    assert low <= score <= high
    assert score == pytest.approx(one(macros, "SELECT name_similarity(?, ?)", [b, a]))  # same either way round


def test_distance(macros):
    # One degree of latitude is about 111.2 km everywhere.
    assert one(macros, "SELECT haversine_m(51.0, 4.0, 52.0, 4.0)") == pytest.approx(111_195, rel=1e-3)
    assert one(macros, "SELECT haversine_m(51.9, 4.3, 51.9, 4.3)") == 0
    assert one(macros, "SELECT distance_score(0, 1000)") == 1
    assert one(macros, "SELECT distance_score(250, 1000)") == pytest.approx(0.75)
    assert one(macros, "SELECT distance_score(5000, 1000)") == 0


def test_occupancy_score(macros):
    assert one(macros, "SELECT occupancy_score(1150, 1150)") == 1
    assert one(macros, "SELECT occupancy_score(1150, 1122)") == 0
    assert one(macros, "SELECT occupancy_score(1000, 1122)") == 0.5  # 1000 is OED "unknown"


def test_search_box_contains_the_radius(macros):
    # A point exactly 1 km north, and one 1 km east, must fall inside the box.
    row = macros.execute("""
        SELECT box_dlat(1000) >= degrees(1000 / 6371008.8),
               haversine_m(51.9, 4.3, 51.9, 4.3 + box_dlon(1000, 51.9)) >= 1000""").fetchall()[0]
    assert row == (True, True)


def test_weights_sum_to_one(macros):
    assert one(macros, "SELECT w_name + w_dist + w_occ FROM settings") == pytest.approx(1.0)
