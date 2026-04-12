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

## Setup

### 1. Install dependencies

```bash
pip install dbt-oracle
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

- Adapter: `dbt-oracle` (pip install dbt-oracle)
- Uses `MERGE` for incremental strategy
- `SYSDATE` / `TRUNC` / `NVL` / `MONTHS_BETWEEN` throughout
- Schema = Oracle user/schema; each layer gets its own schema
- `GRANT SELECT ON {{ this }} TO BDDK_REPORTER` post-hook on regulatory tables
