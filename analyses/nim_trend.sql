/*
  NIM Trend Analysis (Net Faiz Marjı Trendi)
  ═══════════════════════════════════════════
  Month-over-month NIM trend at bank and region level.
  Used by the CFO / ALCO committee for performance monitoring.

  Run: dbt compile --select analyses/nim_trend
       Then execute compiled SQL in your Oracle SQL client or BI tool.
*/

with

nim_monthly as (
    select
        transaction_month,
        region_code,
        region_name,
        sum(total_interest_income_try)      as interest_income_try,
        sum(total_interest_expense_try)     as interest_expense_try,
        sum(net_interest_income_try)        as net_interest_income_try,
        sum(total_fee_income_try)           as fee_income_try,
        sum(earning_assets_try)             as earning_assets_try,
        -- Weighted average NIM for the region
        case
            when sum(earning_assets_try) > 0
            then round(
                sum(net_interest_income_try) * 12
                / sum(earning_assets_try) * 100, 4
            )
            else null
        end                                 as nim_annualised_pct
    from {{ ref('fct_net_interest_margin') }}
    group by transaction_month, region_code, region_name
),

with_mom as (
    select
        m.*,
        lag(nim_annualised_pct) over (
            partition by region_code
            order by transaction_month
        )                                   as prior_month_nim_pct,

        lag(net_interest_income_try) over (
            partition by region_code
            order by transaction_month
        )                                   as prior_month_nii_try,

        -- Month-over-month NIM change (basis points)
        round(
            (nim_annualised_pct - lag(nim_annualised_pct) over (
                partition by region_code
                order by transaction_month
            )) * 100,
            2
        )                                   as nim_change_bps

    from nim_monthly m
)

select *
from with_mom
order by transaction_month desc, region_code
