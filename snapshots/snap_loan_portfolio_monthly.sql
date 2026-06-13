/*
  snap_loan_portfolio_monthly
  ════════════════════════════
  Monthly portfolio-level snapshot of aggregate loan metrics.
  Taken on the first of each month as part of the regulatory run.

  Enables trend analysis: NPL migration, portfolio growth,
  average DPD movement month-over-month.

  Grain: one row per (snapshot_month) — full portfolio aggregated.
*/

{% snapshot snap_loan_portfolio_monthly %}

{{
    config(
        target_schema = 'snapshots',
        unique_key    = 'snapshot_month',
        strategy      = 'check',
        check_cols    = [
            'total_loans',
            'total_outstanding_try',
            'npl_outstanding_try',
            'total_provisions_try',
            'npl_ratio_pct'
        ]
    )
}}

select
    {{ month_start(today()) }}                    as snapshot_month,

    count(*)                                as total_loans,
    count(case when status = 'ACTIVE'  then 1 end)
                                            as active_loans,
    count(case when is_npl = 1         then 1 end)
                                            as npl_loans,

    round(sum(outstanding_principal), 2)   as total_outstanding_try,

    round(sum(
        case when is_npl = 1
             then outstanding_principal else 0 end
    ), 2)                                   as npl_outstanding_try,

    round(sum(provision_amount), 2)        as total_provisions_try,

    round(avg(days_past_due), 2)           as avg_days_past_due,
    max(days_past_due)                     as max_days_past_due,

    -- NPL ratio
    case
        when sum(outstanding_principal) > 0
        then round(
            sum(case when is_npl = 1 then outstanding_principal else 0 end)
            / sum(outstanding_principal) * 100, 4
        )
        else 0
    end                                     as npl_ratio_pct,

    -- Coverage ratio
    case
        when sum(case when is_npl = 1 then outstanding_principal else 0 end) > 0
        then round(
            sum(provision_amount)
            / sum(case when is_npl = 1 then outstanding_principal else 0 end)
            * 100, 4
        )
        else null
    end                                     as coverage_ratio_pct,

    -- BDDK group distribution
    count(case when bddk_group = 1 then 1 end) as grp1_count,
    count(case when bddk_group = 2 then 1 end) as grp2_count,
    count(case when bddk_group = 3 then 1 end) as grp3_count,
    count(case when bddk_group = 4 then 1 end) as grp4_count,
    count(case when bddk_group = 5 then 1 end) as grp5_count

from {{ ref('stg_core_banking__loans') }}

{% endsnapshot %}
