# ──────────────────────────────────────────────────────────────────────────
# Makefile — Turkish Bank dbt project
#
# Usage:
#   make install       Install all Python dependencies
#   make setup         Full first-time setup
#   make run           Run all models
#   make test          Run all tests
#   make lineage       Generate column-level lineage dashboard
#   make ci            Full CI pipeline (run + test + lineage)
# ──────────────────────────────────────────────────────────────────────────

.PHONY: install setup seed run test lint lineage lineage-light docs ci clean help

# ── Install ────────────────────────────────────────────────────────────────
install:
	pip install -r requirements.txt
	dbt deps

# ── First-time setup ───────────────────────────────────────────────────────
setup: install
	dbt debug
	dbt seed

# ── dbt commands ───────────────────────────────────────────────────────────
seed:
	dbt seed

run:
	dbt run

run-staging:
	dbt run --select staging

run-marts:
	dbt run --select marts

run-regulatory:
	dbt run --select tag:regulatory

run-incremental:
	dbt run --select tag:incremental

test:
	dbt test

test-staging:
	dbt test --select staging

test-marts:
	dbt test --select marts

# ── dbt docs (node-level lineage — built into dbt) ─────────────────────────
docs:
	dbt docs generate
	dbt docs serve

# ── Column-level lineage with dbt-colibri ─────────────────────────────────
#
# Steps:
#   1. dbt compile  → generates target/manifest.json
#   2. dbt docs generate → generates target/catalog.json
#   3. colibri generate → reads both, produces dist/index.html
#
lineage: _ensure_artifacts
	colibri generate
	@echo ""
	@echo "Column lineage dashboard ready: dist/index.html"
	@echo "Open it with: open dist/index.html"

# Same as lineage but smaller output file (recommended for large projects)
lineage-light: _ensure_artifacts
	colibri generate --light
	@echo ""
	@echo "Column lineage dashboard (light) ready: dist/index.html"

# Generate artifacts first if they don't exist / are stale
_ensure_artifacts:
	dbt compile
	dbt docs generate

# ── Lint ───────────────────────────────────────────────────────────────────
lint:
	sqlfluff lint models/ --dialect ansi --templater dbt

lint-fix:
	sqlfluff fix models/ --dialect ansi --templater dbt

# ── CI pipeline ────────────────────────────────────────────────────────────
# Runs: seed → compile → run → test → lineage
ci: seed run test lineage
	@echo "CI pipeline complete."

# ── Clean ──────────────────────────────────────────────────────────────────
clean:
	rm -rf target/ dbt_packages/ logs/ dist/

# ── Help ───────────────────────────────────────────────────────────────────
help:
	@echo ""
	@echo "Turkish Bank dbt — available targets:"
	@echo ""
	@echo "  install         Install Python deps + dbt packages"
	@echo "  setup           First-time setup (install + debug + seed)"
	@echo "  run             dbt run (all models)"
	@echo "  run-staging     Run staging layer only"
	@echo "  run-marts       Run marts layer only"
	@echo "  run-regulatory  Run regulatory reports only"
	@echo "  test            dbt test (all)"
	@echo "  docs            Generate + serve dbt docs (node lineage)"
	@echo "  lineage         Generate column-level lineage via dbt-colibri"
	@echo "  lineage-light   Same but smaller file (big projects)"
	@echo "  lint            SQLFluff lint"
	@echo "  lint-fix        SQLFluff auto-fix"
	@echo "  ci              Full CI pipeline"
	@echo "  clean           Remove target/, dist/, logs/"
	@echo ""
