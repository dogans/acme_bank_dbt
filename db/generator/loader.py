"""Create the raw tables and bulk-load a generated dataset into any backend."""
from __future__ import annotations

import logging

from sqlalchemy import Engine

from db.generator.engine import ensure_schemas
from db.generator.schema import TABLES_IN_LOAD_ORDER, metadata

log = logging.getLogger(__name__)

_BATCH = 10_000


def load(engine: Engine, dataset: dict[str, list[dict]], *, recreate: bool = True) -> dict[str, int]:
    """Load ``dataset`` (table-name -> rows) into the database.

    With ``recreate`` the raw tables are dropped and re-created first. Returns
    the row count actually inserted per table.
    """
    ensure_schemas(engine)
    if recreate:
        metadata.drop_all(engine)
        metadata.create_all(engine)
        log.info("Re-created %d raw tables", len(TABLES_IN_LOAD_ORDER))

    counts: dict[str, int] = {}
    for table in TABLES_IN_LOAD_ORDER:
        rows = dataset.get(table.name, [])
        _insert_batched(engine, table, rows)
        counts[table.name] = len(rows)
        log.info("Loaded %-18s %8d rows", table.name, len(rows))
    return counts


def _insert_batched(engine: Engine, table, rows: list[dict]) -> None:
    if not rows:
        return
    with engine.begin() as conn:
        for start in range(0, len(rows), _BATCH):
            conn.execute(table.insert(), rows[start:start + _BATCH])
