import duckdb
import pytest

from assetpipe import outputs, pipeline


@pytest.fixture(scope="session")
def con():
    """The whole pipeline, run once in memory on the sample data."""
    connection = pipeline.run()
    outputs.evaluate(connection)
    yield connection
    connection.close()


@pytest.fixture()
def macros():
    """A bare database with only the settings and macros loaded."""
    connection = duckdb.connect()
    for name in ("00_settings.sql", "01_macros.sql"):
        connection.execute((pipeline.ROOT / "sql" / name).read_text())
    yield connection
    connection.close()
