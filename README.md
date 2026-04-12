# Turkish Bank dbt Project

A production-grade dbt project for a Turkish commercial bank running on Oracle Database.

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

## Setup

### 1. Install dependencies

```bash
pip install -r requirements.txt   # installs dbt-oracle + dbt-colibri
dbt deps
```

### 2. Configure environment variables

```bash
export DBT_ORACLE_USER=dbt_user
export DBT_ORACLE_PASSWORD=secret
export DBT_ORACLE_HOST=db.yourbank.com.tr
export DBT_ORACLE_SERVICE=BANKPDB
```

Copy `profiles.yml` to `~/.dbt/profiles.yml` or set `DBT_PROFILES_DIR=.`

### 3. Test connection

```bash
dbt debug
```

### 4. Load seed reference data

```bash
dbt seed
```

### 5. Run full project

```bash
dbt run
dbt test
```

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
| `generate_schema_name` | oracle_utils | Schema naming convention across envs |
| `safe_divide` | oracle_utils | Division with zero-guard |
| `dpd_bucket` | oracle_utils | Standard DPD bucketing |
| `bddk_group_desc` | oracle_utils | BDDK group descriptions |
| `mask_tckn` | oracle_utils | Turkish National ID masking (PII) |
| `try_convert` | oracle_utils | FX → TRY conversion |
| `npl_ratio` | financial_calculations | NPL ratio % |
| `coverage_ratio` | financial_calculations | Provision coverage % |
| `kkb_score_band` | financial_calculations | KKB score risk bands |

## PII Handling

Fields containing personally identifiable information:
- `tc_kimlik_no` (Turkish National ID) — masked to last 2 digits in staging, never exposed in marts
- `full_name` — available in marts but access-controlled via Oracle VPD policies

## Oracle Notes

- Adapter: `dbt-oracle` (see `requirements.txt`)
- Uses `MERGE` for incremental strategy
- `SYSDATE` / `TRUNC` / `NVL` / `MONTHS_BETWEEN` throughout
- Schema = Oracle user/schema; each layer gets its own schema
- `GRANT SELECT ON {{ this }} TO BDDK_REPORTER` post-hook on regulatory tables

## Toolchain Summary

| Tool | Purpose | How to run |
|------|---------|-----------|
| `dbt-oracle` | dbt adapter for Oracle DB | `dbt run` |
| `dbt-colibri` | Column-level lineage dashboard | `make lineage` |
| `dbt_utils` | Surrogate keys, date helpers | dbt package |
| `audit_helper` | Row-count / value diffing | dbt package |
| `codegen` | Auto-generate source YAML | dbt package |
| `sqlfluff` | SQL linting | `make lint` |
