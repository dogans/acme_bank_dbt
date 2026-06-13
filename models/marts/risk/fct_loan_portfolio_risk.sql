/*
  fct_loan_portfolio_risk
  ════════════════════════
  Aggregated loan portfolio risk view for monitoring dashboards
  and risk committee reporting.

  Key metrics:
    - NPL Ratio = NPL outstanding / Total outstanding
    - Coverage Ratio = Total provisions / NPL outstanding
    - LCR components (simplified)

  Grain: one row per (loan_type, bddk_group, branch_id, currency)
*/

with

loans as (
    select * from {{ ref('fct_loans') }}
),

portfolio as (
    select
        loan_type,
        bddk_group,
        bddk_group_desc,
        branch_id,
        branch_name,
        region_code,
        currency,

        -- ── Volume ───────────────────────────────────────
        count(*)                                as loan_count,
        count(case when status = 'ACTIVE' then 1 end)
                                                as active_loan_count,
        count(case when is_npl = 1 then 1 end)
                                                as npl_loan_count,

        -- ── Principal ────────────────────────────────────
        round(sum(principal_amount), 2)         as total_principal_try,
        round(sum(outstanding_principal_try), 2)
                                                as total_outstanding_try,
        round(sum(
            case when is_npl = 1
                 then outstanding_principal_try
                 else 0 end
        ), 2)                                   as npl_outstanding_try,

        -- ── Provisions ───────────────────────────────────
        round(sum(provision_amount), 2)         as total_provision_try,
        round(sum(
            case when is_npl = 1
                 then provision_amount
                 else 0 end
        ), 2)                                   as npl_provision_try,

        -- ── Collateral ───────────────────────────────────
        round(sum(coalesce(collateral_value, 0)), 2) as total_collateral_try,

        -- ── Overdue ──────────────────────────────────────
        round(sum(total_overdue_amount), 2)     as total_overdue_try,
        round(sum(total_late_interest), 2)      as total_late_interest_try,

        -- ── DPD distribution ─────────────────────────────
        count(case when days_past_due = 0                  then 1 end)
                                                as dpd_0_count,
        count(case when days_past_due between 1 and 30     then 1 end)
                                                as dpd_1_30_count,
        count(case when days_past_due between 31 and 60    then 1 end)
                                                as dpd_31_60_count,
        count(case when days_past_due between 61 and 90    then 1 end)
                                                as dpd_61_90_count,
        count(case when days_past_due > 90                 then 1 end)
                                                as dpd_90_plus_count,

        {{ today() }}                          as snapshot_date

    from loans
    group by
        loan_type,
        bddk_group,
        bddk_group_desc,
        branch_id,
        branch_name,
        region_code,
        currency
),

with_ratios as (
    select
        p.*,

        -- NPL Ratio
        case
            when coalesce(total_outstanding_try, 0) > 0
            then round(
                npl_outstanding_try / total_outstanding_try * 100,
                4
            )
            else 0
        end                                     as npl_ratio_pct,

        -- Coverage Ratio (provisions / NPL exposure)
        case
            when coalesce(npl_outstanding_try, 0) > 0
            then round(
                npl_provision_try / npl_outstanding_try * 100,
                4
            )
            else null
        end                                     as coverage_ratio_pct,

        -- Net NPL after provisions
        greatest(0,
            coalesce(npl_outstanding_try, 0)
            - coalesce(npl_provision_try, 0)
        )                                       as net_npl_try

    from portfolio p
)

select * from with_ratios
