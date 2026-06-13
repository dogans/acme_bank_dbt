/*
  rpt_capital_adequacy
  ═════════════════════
  Credit Risk RWA component for the Capital Adequacy Ratio (CAR).

  Per BDDK Sermaye Yeterliliği Yönetmeliği (Basel III adaptation):
    - Standard approach risk weights applied by asset class
    - Minimum CAR = 12% (BDDK) / 8% (Basel III)
    - Tier 1 minimum = 6% (Basel III)

  This model produces the credit-risk RWA breakdown.
  Treasury must add market-risk and operational-risk RWA
  before final CAR calculation.

  Grain: one row per (report_date, asset_class)
*/

with

loans as (
    select * from {{ ref('fct_loans') }}
    where status in ('ACTIVE', 'NPL', 'RESTRUCTURED')
),

accounts as (
    select * from {{ ref('dim_accounts') }}
    where is_active = 1
),

risk_weights as (
    select risk_category, risk_weight_pct
    from {{ ref('risk_weights') }}
),

-- ── Step 1: Classify each loan into Basel III asset class ─────────────
loan_asset_class as (
    select
        l.loan_id,
        l.customer_type,
        l.loan_type,
        l.outstanding_principal_try                 as gross_exposure_try,
        coalesce(l.collateral_value, 0)                  as collateral_try,

        -- Basel III / BDDK asset class (thresholds come from project vars)
        case
            when l.customer_type = 'RETAIL'
                 and l.outstanding_principal_try <= {{ var('basel_retail_exposure_threshold_try') }}
            then 'RETAIL'
            when l.loan_type = 'MORTGAGE'
                 and l.ltv_ratio <= {{ var('basel_high_ltv_pct') }}
            then 'RESIDENTIAL_MORTGAGE'
            when l.loan_type = 'MORTGAGE'
                 and l.ltv_ratio > {{ var('basel_high_ltv_pct') }}
            then 'RESIDENTIAL_MORTGAGE_HIGH_LTV'
            when l.customer_type in ('CORPORATE', 'SME')
            then 'CORPORATE'
            when l.is_npl = 1
            then 'NPL'
            else 'OTHER'
        end                                         as asset_class

    from loans l
),

loan_rwa as (
    select
        la.asset_class,
        la.gross_exposure_try,
        la.collateral_try,

        -- Credit risk mitigation (CRM): use collateral to reduce exposure
        least(la.collateral_try, la.gross_exposure_try)
                                                    as credit_risk_mitigation_try,

        la.gross_exposure_try
            - least(la.collateral_try, la.gross_exposure_try)
                                                    as net_exposure_try,

        -- Risk weight from seed table
        coalesce(rw.risk_weight_pct, 100)                as risk_weight_pct,

        -- RWA = net exposure * risk weight
        round(
            (la.gross_exposure_try
             - least(la.collateral_try, la.gross_exposure_try))
            * coalesce(rw.risk_weight_pct, 100) / 100,
            2
        )                                           as risk_weighted_assets_try

    from loan_asset_class la
    left join risk_weights rw on la.asset_class = rw.risk_category
),

-- ── Step 2: Aggregate by asset class ──────────────────────────────────
rwa_by_class as (
    select
        {{ today() }}                              as report_date,
        asset_class,
        risk_weight_pct,
        round(sum(gross_exposure_try), 2)           as gross_exposure_try,
        round(sum(credit_risk_mitigation_try), 2)   as credit_risk_mitigation_try,
        round(sum(net_exposure_try), 2)             as net_exposure_try,
        round(sum(risk_weighted_assets_try), 2)     as risk_weighted_assets_try,
        count(*)                                    as exposure_count

    from loan_rwa
    group by asset_class, risk_weight_pct
),

-- ── Step 3: Add interbank / deposit RWA (simplified) ──────────────────
-- Risk weight sourced from the risk_weights seed (INTERBANK_DEPOSITS).
interbank_weight as (
    select risk_weight_pct
    from risk_weights
    where risk_category = 'INTERBANK_DEPOSITS'
),

deposit_rwa as (
    select
        {{ today() }}                              as report_date,
        'INTERBANK_DEPOSITS'                        as asset_class,
        w.risk_weight_pct,
        round(sum(a.balance), 2)                    as gross_exposure_try,
        0                                           as credit_risk_mitigation_try,
        round(sum(a.balance), 2)                    as net_exposure_try,
        round(sum(a.balance) * w.risk_weight_pct / 100, 2) as risk_weighted_assets_try,
        count(*)                                    as exposure_count
    from accounts a
    cross join interbank_weight w
    where a.account_type = 'DEMAND_DEPOSIT'
      and a.currency = 'TRY'
    group by w.risk_weight_pct
),

final as (
    select * from rwa_by_class
    union all
    select * from deposit_rwa
)

select
    report_date,
    asset_class,
    risk_weight_pct,
    gross_exposure_try,
    credit_risk_mitigation_try,
    net_exposure_try,
    risk_weighted_assets_try,
    exposure_count,
    -- Share of total RWA
    round(
        risk_weighted_assets_try
        / sum(risk_weighted_assets_try) over () * 100,
        4
    )                                               as rwa_share_pct
from final
order by risk_weighted_assets_try desc
