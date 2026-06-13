"""Synthetic Core Banking / Card / Risk source data for the Acme Bank project.

Public API:
    build_dataset(seed, n_customers, scale) -> dict[str, list[dict]]
    load(engine, dataset)                   -> dict[str, int]   (row counts)
"""
from db.generator.loader import load
from db.generator.records import build_dataset

__all__ = ["build_dataset", "load"]
