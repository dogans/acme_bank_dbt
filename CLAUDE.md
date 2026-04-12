# CLAUDE.md — Turkish Bank dbt Project

This file is read automatically by Claude Code at the start of every session.
It contains everything needed to work on this project without re-explaining context.

---

## What this project is

A production dbt project for a Turkish commercial bank, running on **Oracle Database**.
It transforms raw Core Banking, Card Management, and Risk System data into analytics-ready
marts and BDDK regulatory reports.

---

## Running the project

```bash
# First-time setup
pip install -r requirements.txt
dbt deps
dbt seed

# Normal development loop
dbt run --select <model_or_path>
dbt test --select <model_or_path>

# Column-level lineage dashboard (dbt-colibri)
make lineage            # → dist/index.html

# Data observability dashboard (Elementary)
dbt run --select elementary   # initialise elementary models first
edr report                    # → opens browser dashboard

# Full pipeline
make ci
```

Never run `dbt run` without a `--select` during development — the full project
includes incremental models that touch large tables.

---

## Project structure

```
models/
  staging/              Views — clean, cast, rename, mask PII. One file per source table.
    core_banking/       CBS_RAW source (customers, accounts, transactions, loans, branches)
    card_system/        CMS_RAW source (credit cards, card transactions)
    risk_system/        RISK_RAW source (KKB/Findeks scores, PD/LGD/EAD)
  intermediate/         Views — business logic and cross-source aggregations
    int_customer_accounts
    int_customer_risk_profile
    int_loan_performance
    int_monthly_interest_income   ← NIM source
    int_transaction_daily_summary
  marts/
    customer/           dim_customers, fct_customer_transactions,
                        fct_customer_churn_signals
    finance/            dim_accounts, fct_transactions, fct_loans,
                        fct_net_interest_margin, fct_branch_performance
    risk/               fct_npl_classification, fct_loan_portfolio_risk
    regulatory/         rpt_bddk_npl, rpt_capital_adequacy,
                        rpt_liquidity_coverage_ratio
macros/                 Reusable SQL macros (Oracle-specific and financial)
seeds/                  Reference data CSVs (BDDK thresholds, FX rates, risk weights)
snapshots/              SCD Type 2: snap_customers, snap_loan_status,
                        snap_loan_portfolio_monthly
tests/                  Custom singular data tests
analyses/               Ad-hoc SQL — compile and run manually in Oracle SQL client
  npl_vintage_analysis
  deposit_concentration
  nim_trend
  customer_segment_profitability
.github/workflows/      CI/CD: ci.yml (lint → compile → run → test → lineage)
```

---

## Database: Oracle

This project targets **Oracle 19c+**. Everything must be valid Oracle SQL.

Key Oracle rules to follow:
- Use `NVL()` not `COALESCE()` (both work but NVL is idiomatic here)
- Use `SYSDATE` / `TRUNC(date, 'MM')` / `MONTHS_BETWEEN()` / `ADD_MONTHS()`
- Use `||` for string concatenation, not `CONCAT()`
- Date literals: `DATE '2024-01-01'` or `TO_DATE('2024-01-01', 'YYYY-MM-DD')`
- No `BOOLEAN` type — use `NUMBER(1)` with values 0/1
- Row limiting: `FETCH FIRST N ROWS ONLY` (Oracle 12c+), not `LIMIT`
- Incremental strategy is `merge` (Oracle supports `MERGE INTO`)
- `DUAL` table for dummy selects: `SELECT 1 FROM DUAL`
- String lengths: `VARCHAR2(n)` not `VARCHAR(n)`

The dbt adapter is `dbt-oracle`. Profile type is `oracle`.

---

## Naming conventions

| Pattern | Example | Layer |
|---------|---------|-------|
| `stg_<source>__<entity>` | `stg_core_banking__customers` | Staging |
| `int_<description>` | `int_loan_performance` | Intermediate |
| `dim_<entity>` | `dim_customers` | Mart dimension |
| `fct_<event_or_fact>` | `fct_transactions` | Mart fact |
| `rpt_<regulator>_<topic>` | `rpt_bddk_npl` | Regulatory report |
| `snap_<entity>` | `snap_customers` | Snapshot |

Double underscore (`__`) separates source system from entity in staging names.
Source system names must match the `sources.yml` source `name:` exactly.

---

## Schema layout (per environment)

| dbt path | dev schema | prod schema |
|----------|-----------|-------------|
| staging | `DEV_TURKISH_BANK_STAGING` | `STAGING` |
| intermediate | `DEV_TURKISH_BANK_INTERMEDIATE` | `INTERMEDIATE` |
| marts/customer | `DEV_TURKISH_BANK_MARTS` | `MARTS` |
| marts/regulatory | `DEV_TURKISH_BANK_MARTS` | `MARTS` |
| seeds | `DEV_TURKISH_BANK_REF_DATA` | `REF_DATA` |
| snapshots | `DEV_TURKISH_BANK_SNAPSHOTS` | `SNAPSHOTS` |

Schema naming is controlled by `macros/generate_schema_name.sql`.
In prod, schemas are used exactly as defined in `dbt_project.yml`.
In dev/ci, they are prefixed with the target schema (e.g. `DEV_TURKISH_BANK_`).

---

## Materializations

| Model type | Materialization | Reason |
|------------|----------------|--------|
| Staging (most) | `view` | Cheap, always current |
| `stg_*__transactions` | `incremental` (merge) | High volume |
| `stg_*__loan_payments` | `incremental` (merge) | High volume |
| `stg_*__card_transactions` | `incremental` (merge) | High volume |
| `fct_transactions` | `incremental` (merge) | High volume |
| `fct_customer_transactions` | `incremental` (merge) | High volume |
| Intermediate | `view` | Aggregates — cheap to recompute |
| Mart dims/facts | `table` | Query performance |
| Regulatory reports | `table` | Stability for submissions |

When editing an incremental model, respect the `{% if is_incremental() %}` filter.
The lookback window is already defined in each model — do not change it without
understanding the data volume implications.

---

## Macros

Prefer these project macros over writing raw Oracle SQL:

| Macro | File | Use instead of |
|-------|------|---------------|
| `safe_divide(num, den)` | `oracle_utils` | `num / den` (avoids ORA-01476) |
| `date_diff_days(end, start)` | `oracle_utils` | Manual date subtraction |
| `dpd_bucket(dpd_col)` | `oracle_utils` | Inline CASE for DPD bands |
| `bddk_group_desc(group_col)` | `oracle_utils` | Inline CASE for BDDK names |
| `mask_tckn(col)` | `oracle_utils` | Inline CASE for TC ID masking |
| `try_convert(amt, ccy, rate)` | `oracle_utils` | Inline FX conversion CASE |
| `provision_amount(outstanding, rate)` | `financial_calculations` | Inline multiplication |
| `npl_ratio(npl, total)` | `financial_calculations` | Inline division |
| `kkb_score_band(score)` | `financial_calculations` | Inline CASE for score bands |
| `get_current_reporting_period()` | `get_current_reporting_period` | `TRUNC(SYSDATE, 'MM')` |

---

## PII rules — strict

- `tc_kimlik_no` (Turkish National ID, 11 digits) — **never appears in any model output**.
  It is masked in `stg_core_banking__customers` using the `mask_tckn()` macro to `tc_id_masked`
  (shows only last 2 digits). The masked column stops at `dim_customers` — it must not flow
  into any fact table, regulatory report, or analysis.
- `full_name` — allowed in `dim_customers` and `dim_accounts` only. Controlled via Oracle VPD.
- Never add `tc_kimlik_no` to any model, even for debugging.

---

## Testing expectations

Every model must have a YAML file (`_<layer>__models.yml` or `sources.yml`) with:
- `unique` and `not_null` on every primary/surrogate key column
- `accepted_values` on every status/type/enum column
- `relationships` on every foreign key column (staging layer)

Custom tests live in `tests/` and follow the naming pattern `assert_<rule>.sql`.
They must return zero rows to pass (dbt singular test convention).

When adding a new model, add its YAML entry before the SQL file, then write the SQL.

---

## Seeds

Reference data that changes infrequently. Update the CSV and run `dbt seed`.

| Seed | Purpose | Update frequency |
|------|---------|-----------------|
| `loan_classification_thresholds` | BDDK Group DPD limits and provision rates | When BDDK regulation changes |
| `branch_regions` | Branch → region mapping | When branches open/close |
| `currency_codes` | FX rates (TRY equivalent) | **Daily** — Finance team updates this |
| `risk_weights` | Basel III / BDDK risk weight % | When capital regulation changes |

`currency_codes.try_rate` values are manually maintained. Do not hardcode FX rates
in model SQL — always join to `{{ ref('currency_codes') }}`.

---

## Regulatory context

| Term | Turkish | Meaning |
|------|---------|---------|
| BDDK | Bankacılık Düzenleme ve Denetleme Kurumu | Turkish Banking Regulator |
| TCMB | Türkiye Cumhuriyet Merkez Bankası | Central Bank of Turkey |
| KKB / Findeks | Kredi Kayıt Bürosu | Credit Bureau (credit scores) |
| NPL | Takipteki Kredi | Non-Performing Loan |
| DPD | Gecikme Günü | Days Past Due |
| CAR / SYR | Sermaye Yeterliliği Rasyosu | Capital Adequacy Ratio (min 12% BDDK) |
| LDR / KMO | Kredi/Mevduat Oranı | Loan-to-Deposit Ratio |

BDDK loan groups:
- **Group 1** (Standart) — DPD 0–29, 0% provision, performing
- **Group 2** (Yakın İzleme) — DPD 30–89, 0% provision, watch list
- **Group 3** (Tahsil İmkânı Sınırlı) — DPD 90–179, **min 20% provision**, NPL
- **Group 4** (Tahsili Şüpheli) — DPD 180–359, **min 50% provision**, NPL
- **Group 5** (Zarar) — DPD 360+, **100% provision**, NPL

Groups 3–5 are NPL (`is_npl = 1`). The `loan_classification_thresholds` seed is
the single source of truth for these thresholds — always join to it, never hardcode.

---

## Column-level lineage

After any significant model change, regenerate the lineage dashboard:

```bash
make lineage
# opens dist/index.html — trace how any column flows through the project
```

This requires `dbt compile` + `dbt docs generate` to have been run first
(the Makefile target handles this automatically).

---

## Toolchain

| Tool | Purpose | Command |
|------|---------|---------|
| `dbt-oracle` | dbt adapter for Oracle | `dbt run` |
| `dbt-colibri` | Column-level lineage dashboard | `make lineage` |
| `elementary-data` | Data observability & anomaly detection | `edr report` |
| `dbt_utils` | Surrogate keys, helpers | dbt package |
| `audit_helper` | Row-count diffing between runs | dbt package |
| `codegen` | Generate source YAML stubs | dbt package |
| `sqlfluff` | SQL linting | `make lint` |
| `pre-commit` | Git hook enforcement | `pre-commit install` |

CI pipeline: `.github/workflows/ci.yml`
  - Lint (SQLFluff) → Compile → Run (staging, intermediate, marts) → Test → Colibri lineage artifact

## What not to do

- Do not use `LIMIT` — Oracle uses `FETCH FIRST N ROWS ONLY`
- Do not use `CURRENT_DATE` — use `TRUNC(SYSDATE)`
- Do not use `BOOLEAN` columns — use `NUMBER(1)` (0/1)
- Do not hardcode FX rates — always join to `{{ ref('currency_codes') }}`
- Do not hardcode BDDK provision rates — always join to `{{ ref('loan_classification_thresholds') }}`
- Do not expose `tc_kimlik_no` in any model
- Do not run `dbt run` without `--select` in dev (full run hits large incremental tables)
- Do not add `profiles.yml` to git (it is gitignored — contains credentials)
- Do not change the `generate_schema_name` macro without understanding the env isolation logic

---

## Environment variables required

```bash
DBT_ORACLE_USER         # dev/ci database user
DBT_ORACLE_PASSWORD     # dev/ci password
DBT_ORACLE_HOST         # Oracle host
DBT_ORACLE_SERVICE      # Oracle service name (e.g. ORCLPDB1)

# Prod only
DBT_ORACLE_USER_PROD
DBT_ORACLE_PASSWORD_PROD
DBT_ORACLE_HOST_PROD
DBT_ORACLE_SERVICE_PROD
```
