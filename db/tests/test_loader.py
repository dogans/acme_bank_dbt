"""End-to-end loader test against a throwaway DuckDB database."""
from __future__ import annotations

from pathlib import Path

import pytest
from sqlalchemy import create_engine, text

from db.generator.loader import load
from db.generator.records import build_dataset
from db.generator.schema import TABLES_IN_LOAD_ORDER


@pytest.fixture()
def duckdb_engine(tmp_path: Path):
    engine = create_engine(f"duckdb:///{tmp_path / 'test.duckdb'}")
    yield engine
    engine.dispose()


def test_load_creates_schemas_and_rows(duckdb_engine):
    dataset = build_dataset(seed=42, n_customers=150)
    counts = load(duckdb_engine, dataset)

    # Row counts returned match what we generated.
    for table in TABLES_IN_LOAD_ORDER:
        assert counts[table.name] == len(dataset[table.name])

    # Data is actually queryable in the CBS_RAW schema.
    with duckdb_engine.connect() as conn:
        n = conn.execute(text('SELECT count(*) FROM "CBS_RAW".musteriler')).scalar()
        assert n == 150
        n_branches = conn.execute(text('SELECT count(*) FROM "CBS_RAW".subeler')).scalar()
        assert n_branches == 50


def test_load_is_idempotent_with_recreate(duckdb_engine):
    dataset = build_dataset(seed=42, n_customers=100)
    load(duckdb_engine, dataset)
    load(duckdb_engine, dataset)  # second load drops + recreates, no duplicates
    with duckdb_engine.connect() as conn:
        n = conn.execute(text('SELECT count(*) FROM "CBS_RAW".musteriler')).scalar()
        assert n == 100
