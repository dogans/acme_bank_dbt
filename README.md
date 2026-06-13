# Acme Bank dbt Project

A production-grade dbt project for a Turkish commercial bank. **Database-agnostic** —
the same models run on **DuckDB, PostgreSQL, SQL Server (2022+), and Oracle** via a
cross-database macro layer. DuckDB is the default and needs zero setup.

## Quickstart (DuckDB — no server)

```bash
python -m venv myenv && source myenv/bin/activate   # virtual env (once)
pip install -r requirements.txt
dbt deps
python -m db.generator.cli          # generate + load synthetic source data
dbt seed                            # load reference seeds
dbt build                           # run + snapshot + test (all green)
```

That's it — `db/acme_bank.duckdb` now holds the raw data and all models/marts.

### Seeing the SQL a model produces

After `dbt run`/`dbt build`, dbt writes the compiled SQL to `target/`:

```bash
# Pure business-logic SQL (ref()/source()/macros resolved, no CREATE wrapper)
cat target/compiled/acme_bank_dbt/models/staging/core_banking/stg_core_banking__customers.sql

# Exact SQL sent to the DB (includes the CREATE VIEW/TABLE wrapper)
cat target/run/acme_bank_dbt/models/staging/core_banking/stg_core_banking__customers.sql

dbt compile --select <model>          # produce the SQL without touching the DB
dbt show     --select <model> --limit 20   # preview the resulting rows
```

More debugging tips: `docs/dbt_cheatsheet.md`.

### Other databases

```bash
make db-up TARGET=postgres          # start just the Postgres container
# make db-up TARGET=sqlserver       # or SQL Server 2022 (+ creates the DB)
# make db-up-all                    # or both at once
python -m db.generator.cli --target postgres
dbt build --target postgres         # or sqlserver / oracle
```

## Architecture

```
Sources (CBS_RAW, CMS_RAW, RISK_RAW)
    │
    ▼
Staging          (views — clean, rename, cast, mask PII)
    │
    ▼
Intermediate     (views — business logic, aggregations)
    │
    ▼
Marts            (tables — analytics-ready, BI-consumable)
    ├── customer/     dim_customers, fct_customer_transactions
    ├── finance/      dim_accounts, fct_transactions, fct_loans
    ├── risk/         fct_npl_classification, fct_loan_portfolio_risk
    └── regulatory/   rpt_bddk_npl, rpt_capital_adequacy
```

## Regulatory Context

| Regulator | Reports produced | Cadence |
|-----------|-----------------|---------|
| BDDK | NPL (Takipteki Krediler), Capital Adequacy (SYR) | Monthly |
| TCMB | Liquidity data inputs | Weekly |
| Internal | Portfolio risk, customer analytics | Daily |

## Column-Level Lineage (dbt-colibri)

[dbt-colibri](https://github.com/b-ned/dbt-colibri) adds column-level lineage to dbt Core projects.
It reads the dbt artifacts (`manifest.json` + `catalog.json`) that dbt already produces and generates
a self-hosted interactive HTML dashboard — no cloud account, no vendor lock-in.

### How it works

```
dbt compile          →  target/manifest.json  (SQL parse tree + node graph)
dbt docs generate    →  target/catalog.json   (column types from the DB)
colibri generate     →  dist/index.html       (interactive column lineage dashboard)
```

### Generate the dashboard

```bash
# One command — Makefile handles artifacts automatically
make lineage

# For very large projects (smaller output file)
make lineage-light

# Or manually
dbt compile
dbt docs generate
colibri generate          # → dist/index.html
```

Open `dist/index.html` in any browser — no server needed.

> **colibri vs `dbt docs`:** colibri's `dist/index.html` is self-contained (open
> directly). dbt's own docs site (`target/index.html`) is **node-level** and must
> be served — `dbt docs serve` (add `--port 8081` if 8080 is taken, e.g. by
> Airflow); opening that file directly shows a blank page because it fetches the
> JSON artifacts. Both read the same `manifest.json` + `catalog.json`.

### What you can see

- **Column-level DAG** — trace any column from a regulatory report back to its raw source table
- **Compiled SQL per column** — see exactly how a column is derived at each transformation step
- **Upstream/downstream impact** — select a source column and see every mart that depends on it
- **PII column tracking** — instantly find all models that carry `tc_id_masked` or `full_name`

### Example lineage paths in this project

```
CBS_RAW.musteriler.tc_kimlik_no
  → stg_core_banking__customers.tc_id_masked   (masked in staging)
  → dim_customers.tc_id_masked                 (PII boundary stops here)

CBS_RAW.krediler.kalan_anapara
  → stg_core_banking__loans.outstanding_principal
  → int_loan_performance.outstanding_principal
  → fct_loans.outstanding_principal_try         (FX-converted)
  → fct_npl_classification.outstanding_principal_try
  → rpt_bddk_npl.gross_npl_try                 (aggregated for BDDK)
```

### CI integration

The `make ci` target runs the full pipeline including lineage generation.
In GitHub Actions / Jenkins, publish `dist/` as a build artifact so every
team member can view the latest column lineage without running dbt locally.

---

## Synthetic data generator

`db/generator` is a small, functional Python package that creates realistic,
internally-consistent Core Banking / Card / Risk data and loads it into any
backend (one SQLAlchemy code path for all dialects).

```bash
python -m db.generator.cli --target duckdb --customers 2000   # default
python -m db.generator.cli --target postgres --customers 5000

pytest -m "not performance"     # generator unit + loader tests
ruff check .                    # lint
```

Reference values (FX rates, BDDK provision rates) mirror the seeds, so the
generated data is consistent with the thresholds the models join to.

## Running Specific Layers

```bash
# Staging only
dbt run --select staging

# Finance mart only
dbt run --select marts/finance

# Risk models + their upstream dependencies
dbt run --select +marts/risk

# Regulatory reports
dbt run --select tag:regulatory

# Incremental models only
dbt run --select tag:incremental
```

## Model Tags

| Tag | Description |
|-----|-------------|
| `staging` | Raw → cleaned views |
| `intermediate` | Business logic views |
| `mart` | Analytics tables |
| `incremental` | Incremental models (transactions, payments) |
| `regulatory` | BDDK/regulatory report tables |
| `risk` | Risk analytics |
| `finance` | Finance analytics |
| `customer` | Customer analytics |
| `high_volume` | Large tables — run with care |
| `core_banking` | Core Banking System sources |
| `card_system` | Card Management System sources |

## Key Business Concepts

### BDDK Loan Classification
| Group | Name (TR) | DPD | Min Provision |
|-------|-----------|-----|---------------|
| 1 | Standart Nitelikli | 0–29 | 0% |
| 2 | Yakın İzleme | 30–89 | 0% |
| 3 | Tahsil İmkânı Sınırlı | 90–179 | **20%** |
| 4 | Tahsili Şüpheli | 180–359 | **50%** |
| 5 | Zarar Niteliğindeki | 360+ | **100%** |

Groups 3–5 are NPL (Takipteki Kredi).

### Key Metrics
- **NPL Ratio** = NPL Outstanding / Total Outstanding × 100
- **Coverage Ratio** = Provisions / NPL Outstanding × 100
- **LDR (KMO)** = Total Loans / Total Deposits × 100
- **CAR (SYR)** = (Tier1 + Tier2 Capital) / RWA × 100 ≥ 12% (BDDK minimum)

## Snapshots (SCD Type 2)

| Snapshot | Tracks | Purpose |
|----------|--------|---------|
| `snap_customers` | status, segment, branch | Audit trail, historical segmentation |
| `snap_loan_status` | bddk_group, dpd, provision | NPL reclassification history, vintage analysis |

## Tests

```bash
dbt test                          # All tests
dbt test --select staging         # Staging layer only
dbt test --select tag:regulatory  # Regulatory models
```

Custom tests in `tests/`:
- `assert_active_account_balance_non_negative` — no negative balances for active accounts
- `assert_loan_provision_rate_matches_bddk_group` — provision rates meet BDDK minimums
- `assert_outstanding_not_exceeds_principal` — outstanding ≤ original principal
- `assert_npl_customer_flag_consistent` — NPL flag on dim_customers is accurate

## Macros

| Macro | File | Purpose |
|-------|------|---------|
| `today`, `month_start`, `days_between`, `add_days`, `years_since` | cross_db | Cross-database date helpers |
| `proper_case`, `year_of`, `str_length`, `str_substr` | cross_db | Cross-database scalar helpers |
| `generate_schema_name` | generate_schema_name | Schema naming across envs |
| `safe_divide` | utils | Division with zero-guard |
| `dpd_bucket` | utils | Standard DPD bucketing |
| `bddk_group_desc` | utils | BDDK group descriptions |
| `mask_tckn` | utils | Turkish National ID masking (PII) |
| `try_convert` | utils | FX → TRY conversion |
| `npl_ratio`, `coverage_ratio`, `kkb_score_band` | financial_calculations | Financial metrics |

## Cross-database design

Models contain **no vendor-specific SQL**. Every divergent function is routed
through `macros/cross_db.sql` (dispatched with `adapter.dispatch`) or dbt's own
cross-db macros (`dbt.date_trunc`, `dbt.dateadd`, `dbt.concat`, …). Incremental
strategy is `var('incremental_strategy')` (default `delete+insert`; Oracle can
override to `merge`). See `CLAUDE.md > Databases` for the full do/don't table.

## PII Handling

- `tc_kimlik_no` (Turkish National ID) — masked to last 2 digits via the
  `mask_tckn()` macro in staging; never exposed in marts.
- `full_name` — available in `dim_*` only, access-controlled (Oracle VPD in prod).

## Learning & docs

- `docs/sifirdan_dbt_projesi.md` — how you'd build a dbt project **from scratch**,
  what each folder does, common pitfalls, and whether to learn via this repo vs.
  the official dbt tutorial (TR).
- `docs/dbt_cheatsheet.md` — day-to-day dbt command cheatsheet (TR).

## Ad-hoc analyses

`analyses/` holds exploratory SQL (NPL vintage, deposit concentration, NIM
trend, segment profitability). Like the models, they are dialect-neutral.
Compile, then run the result in your SQL client / BI tool:

```bash
dbt compile --select analyses/nim_trend
# → target/compiled/acme_bank_dbt/analyses/nim_trend.sql
```

## Toolchain Summary

| Tool | Purpose | How to run |
|------|---------|-----------|
| `dbt-duckdb` | default / reference + CI adapter | `dbt build` |
| `dbt-postgres` / `dbt-sqlserver` / `dbt-oracle` | other backends | `--target …` |
| `dbt-colibri` | Column-level lineage dashboard | `make lineage` |
| `dbt_utils` / `audit_helper` / `codegen` | dbt packages | — |
| `sqlfluff` | SQL linting (DuckDB dialect) | `make lint-sql` |
| `ruff` / `pytest` | Python lint + generator tests | `make py-test` |
