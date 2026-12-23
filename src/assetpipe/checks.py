"""Check the output with other people's software.

Two outside checks, both optional (`uv sync --group check`):
  * the Oasis validator (ods-tools) reads each OED location file;
  * physrisk reads the asset list and builds its own asset objects from it.
If a package is not installed the check is reported as skipped.
"""

from __future__ import annotations

import json
from collections import Counter
from pathlib import Path

Result = tuple[str, bool | None, str]  # name, passed (None = skipped), message


def check_oed_file(path: Path) -> Result:
    name = f"Oasis validator, {path.name}"
    try:
        from ods_tools.oed import OedExposure
    except ImportError:
        return name, None, "ods-tools is not installed"
    try:
        exposure = OedExposure(location=str(path), check_oed=False)
        exposure.check()  # raises on any error-level problem
    except Exception as err:  # the validator raises its own exception types
        return name, False, str(err).strip().splitlines()[0][:300]
    return name, True, f"{len(exposure.location.dataframe):,} rows accepted"


def check_physrisk(path: Path) -> Result:
    name = f"physrisk, {path.name}"
    try:
        from physrisk.api.v1.common import Assets
        from physrisk.requests import create_assets
    except ImportError:
        return name, None, "physrisk-lib is not installed"
    try:
        request_assets = Assets(**json.loads(path.read_text()))
        built, _financial = create_assets(request_assets)
    except Exception as err:
        return name, False, str(err).strip().splitlines()[0][:300]
    kinds = Counter(type(a).__name__ for a in built)
    summary = ", ".join(f"{n} {kind}" for kind, n in kinds.most_common())
    return name, True, f"{len(built):,} assets built ({summary})"


def run_all(out_dir: Path) -> list[Result]:
    results = [check_oed_file(p) for p in sorted((out_dir / "oed").glob("*_location.csv"))]
    results.append(check_physrisk(out_dir / "physrisk_assets.json"))
    return results
