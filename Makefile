# ──────────────────────────────────────────────────────────────────────────
# Makefile — Acme Bank dbt project (multi-database)
#
# Pick a backend with TARGET (default: duckdb — zero setup):
#   make build                  # DuckDB
#   make build TARGET=postgres  # Postgres (run `make db-up` first)
#
#   make help                   # list all targets
# ──────────────────────────────────────────────────────────────────────────

TARGET ?= duckdb
CUSTOMERS ?= 2000

.PHONY: install setup db-up db-up-all db-down gen-data seed run build test \
        freshness snapshot lint lint-sql py-test test-all lineage lineage-light \
        docs ci clean help

# ── Setup ──────────────────────────────────────────────────────────────────
install:
	pip install -r requirements.txt
	dbt deps

setup: install gen-data seed
	dbt debug --target $(TARGET)

# ── Local databases (Docker) ────────────────────────────────────────────────
# Brings up only the container for the current TARGET (default duckdb = none).
#   make db-up TARGET=postgres
#   make db-up TARGET=sqlserver
#   make db-up TARGET=oracle
#   make db-up-all            # postgres + sqlserver together
db-up:
	@case "$(TARGET)" in \
	  postgres)  docker compose up -d postgres ;; \
	  sqlserver) docker compose up -d sqlserver mssql-init ;; \
	  oracle)    docker compose --profile oracle up -d oracle ;; \
	  duckdb)    echo "DuckDB needs no container — it's a local file (default)." ;; \
	  *) echo "Unknown TARGET='$(TARGET)' (use duckdb|postgres|sqlserver|oracle)"; exit 1 ;; \
	esac

db-up-all:
	docker compose up -d postgres sqlserver mssql-init

db-down:
	docker compose down

# ── Generate + load synthetic source data ──────────────────────────────────
gen-data:
	python -m db.generator.cli --target $(TARGET) --customers $(CUSTOMERS)

# ── dbt ─────────────────────────────────────────────────────────────────────
seed:
	dbt seed --target $(TARGET)

run:
	dbt run --target $(TARGET)

snapshot:
	dbt snapshot --target $(TARGET)

test:
	dbt test --target $(TARGET)

freshness:
	dbt source freshness --target $(TARGET)

# Full pipeline: seed + run + snapshot + test in dependency order
build:
	dbt build --target $(TARGET)

# ── Linting & Python tests ──────────────────────────────────────────────────
lint: lint-sql
	ruff check .

lint-sql:
	sqlfluff lint models/ --dialect duckdb --templater dbt

py-test:
	pytest -m "not performance"

test-all: py-test build

# ── dbt docs (node-level lineage) ───────────────────────────────────────────
docs:
	dbt docs generate --target $(TARGET)
	dbt docs serve

# ── Column-level lineage (dbt-colibri) ──────────────────────────────────────
lineage: _artifacts
	colibri generate
	@echo "Lineage dashboard ready: dist/index.html"

lineage-light: _artifacts
	colibri generate --light

_artifacts:
	dbt compile --target $(TARGET)
	dbt docs generate --target $(TARGET)

# ── Full local CI (mirror of .github/workflows/ci.yml) ──────────────────────
ci: lint py-test gen-data seed freshness build lineage
	@echo "CI pipeline complete."

# ── Clean ───────────────────────────────────────────────────────────────────
clean:
	rm -rf target/ dbt_packages/ logs/ dist/ db/*.duckdb db/*.duckdb.wal
	find . -type d -name __pycache__ -prune -exec rm -rf {} +

help:
	@echo ""
	@echo "Acme Bank dbt — targets (set TARGET=duckdb|postgres|sqlserver|oracle):"
	@echo ""
	@echo "  install        Install Python deps + dbt packages"
	@echo "  setup          install + generate data + seed + dbt debug"
	@echo "  db-up          Start the container for TARGET (postgres|sqlserver|oracle)"
	@echo "  db-up-all      Start Postgres + SQL Server together"
	@echo "  db-down        Stop all DB containers"
	@echo "  gen-data       Generate & load synthetic source data (CUSTOMERS=$(CUSTOMERS))"
	@echo "  seed/run/test/snapshot/freshness/build   dbt commands"
	@echo "  lint           SQLFluff + ruff"
	@echo "  py-test        pytest (generator unit tests)"
	@echo "  test-all       py-test + dbt build"
	@echo "  lineage        Column-level lineage dashboard (dbt-colibri)"
	@echo "  ci             Full local pipeline"
	@echo "  clean          Remove target/, dist/, local duckdb files, caches"
	@echo ""
