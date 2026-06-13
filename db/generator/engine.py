"""Database engine construction and schema bootstrap, one path per dialect.

Connection details come from environment variables whose names and defaults
mirror ``profiles.yml`` exactly, so the generator and dbt always agree on where
the data lives.
"""
from __future__ import annotations

import logging
import os

from sqlalchemy import Engine, create_engine, text

from db.generator.schema import SCHEMAS

log = logging.getLogger(__name__)

SUPPORTED_TARGETS = ("duckdb", "postgres", "sqlserver", "oracle")


def _url(target: str) -> str:
    if target == "duckdb":
        return f"duckdb:///{os.environ.get('DBT_DUCKDB_PATH', 'db/acme_bank.duckdb')}"
    if target == "postgres":
        return (
            "postgresql+psycopg2://"
            f"{os.environ.get('DBT_PG_USER', 'acme')}:"
            f"{os.environ.get('DBT_PG_PASSWORD', 'acme')}@"
            f"{os.environ.get('DBT_PG_HOST', 'localhost')}:"
            f"{os.environ.get('DBT_PG_PORT', '5432')}/"
            f"{os.environ.get('DBT_PG_DATABASE', 'acme_bank')}"
        )
    if target == "sqlserver":
        driver = os.environ.get("DBT_MSSQL_DRIVER", "ODBC Driver 18 for SQL Server").replace(" ", "+")
        return (
            "mssql+pyodbc://"
            f"{os.environ.get('DBT_MSSQL_USER', 'sa')}:"
            f"{os.environ.get('DBT_MSSQL_PASSWORD', 'Acme_Strong_Pass1')}@"
            f"{os.environ.get('DBT_MSSQL_HOST', 'localhost')}:"
            f"{os.environ.get('DBT_MSSQL_PORT', '1433')}/"
            f"{os.environ.get('DBT_MSSQL_DATABASE', 'acme_bank')}"
            f"?driver={driver}&TrustServerCertificate=yes&Encrypt=yes"
        )
    if target == "oracle":
        return (
            "oracle+oracledb://"
            f"{os.environ.get('DBT_ORACLE_USER', 'acme')}:"
            f"{os.environ.get('DBT_ORACLE_PASSWORD', 'acme')}@"
            f"{os.environ.get('DBT_ORACLE_HOST', 'localhost')}:"
            f"{os.environ.get('DBT_ORACLE_PORT', '1521')}/"
            f"?service_name={os.environ.get('DBT_ORACLE_SERVICE', 'XEPDB1')}"
        )
    raise ValueError(f"Unsupported target {target!r}; choose one of {SUPPORTED_TARGETS}")


def build_engine(target: str) -> Engine:
    """Create a SQLAlchemy engine for one of the supported targets."""
    if target not in SUPPORTED_TARGETS:
        raise ValueError(f"Unsupported target {target!r}; choose one of {SUPPORTED_TARGETS}")
    return create_engine(_url(target))


def ensure_schemas(engine: Engine) -> None:
    """Create the CBS_RAW / CMS_RAW / RISK_RAW schemas if they do not exist."""
    dialect = engine.dialect.name
    with engine.begin() as conn:
        for schema in SCHEMAS:
            for stmt in _create_schema_sql(dialect, schema):
                conn.execute(text(stmt))
    log.info("Ensured schemas exist: %s", ", ".join(SCHEMAS))


def _create_schema_sql(dialect: str, schema: str) -> list[str]:
    if dialect in ("duckdb", "postgresql"):
        return [f'CREATE SCHEMA IF NOT EXISTS "{schema}"']
    if dialect == "mssql":
        return [
            f"IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = '{schema}') "
            f"EXEC('CREATE SCHEMA [{schema}]')"
        ]
    if dialect == "oracle":
        # In Oracle a "schema" is a user; creating one needs DBA privileges and
        # is environment-specific, so we leave it to the Oracle bootstrap script.
        log.warning("Oracle: assuming schema/user %s already exists", schema)
        return []
    raise ValueError(f"Unknown dialect {dialect!r}")
