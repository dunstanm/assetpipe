"""Command line: `assetpipe run` and `assetpipe check`."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from . import checks, outputs, pipeline


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="assetpipe", description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    run = sub.add_parser("run", help="run the pipeline and write data/out/")
    run.add_argument("--out", type=Path, default=pipeline.ROOT / "data" / "out", help="output folder")
    check = sub.add_parser("check", help="check the output with the Oasis validator and with physrisk")
    check.add_argument("--out", type=Path, default=pipeline.ROOT / "data" / "out", help="output folder")
    args = parser.parse_args(argv)

    if args.command == "run":
        args.out.mkdir(parents=True, exist_ok=True)
        try:
            con = pipeline.run(args.out / "assets.duckdb")
        except pipeline.PipelineError as err:
            print(f"Stopped: {err}", file=sys.stderr)
            return 1
        evaluated = outputs.evaluate(con)
        text = outputs.report(con, evaluated)
        for path in outputs.write_outputs(con, args.out):
            print(f"wrote {path}")
        (args.out / "report.md").write_text(text)
        print(f"wrote {args.out / 'report.md'}\n")
        print(text)
        con.close()
        return 0

    results = checks.run_all(args.out)
    for name, ok, message in results:
        print(f"{'ok  ' if ok else 'FAIL' if ok is False else 'skip'}  {name}: {message}")
    return 1 if any(ok is False for _, ok, _ in results) else 0


if __name__ == "__main__":
    raise SystemExit(main())
