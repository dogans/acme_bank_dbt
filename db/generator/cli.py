"""Command-line entry point for generating and loading the Acme Bank ODS data.

Examples:
    python -m db.generator.cli                       # DuckDB, 2000 customers
    python -m db.generator.cli --target postgres
    python -m db.generator.cli --target sqlserver --customers 5000
"""
from __future__ import annotations

import argparse
import logging
import sys

from db.generator.engine import SUPPORTED_TARGETS, build_engine
from db.generator.loader import load
from db.generator.records import build_dataset

log = logging.getLogger("acme.datagen")


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Generate and load Acme Bank ODS data.")
    parser.add_argument("--target", choices=SUPPORTED_TARGETS, default="duckdb",
                        help="Database backend (default: duckdb).")
    parser.add_argument("--customers", type=int, default=2_000,
                        help="Number of customers to generate (default: 2000).")
    parser.add_argument("--seed", type=int, default=42,
                        help="Random seed for reproducibility (default: 42).")
    parser.add_argument("--no-recreate", action="store_true",
                        help="Do not drop/recreate the raw tables before loading.")
    parser.add_argument("--log-level", default="INFO",
                        help="Logging level (default: INFO).")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    logging.basicConfig(level=args.log_level.upper(),
                        format="%(asctime)s %(levelname)-7s %(message)s")

    log.info("Generating dataset: %d customers, seed=%d", args.customers, args.seed)
    dataset = build_dataset(seed=args.seed, n_customers=args.customers)

    log.info("Connecting to target: %s", args.target)
    engine = build_engine(args.target)

    counts = load(engine, dataset, recreate=not args.no_recreate)
    total = sum(counts.values())
    log.info("Done. Loaded %d rows across %d tables into %s.", total, len(counts), args.target)
    return 0


if __name__ == "__main__":
    sys.exit(main())
