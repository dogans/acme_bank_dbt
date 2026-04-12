/*
  fct_loans
  ═════════
  Loan fact table combining loan master data with performance
  metrics from int_loan_performance.

  Grain: one row per loan (current state snapshot)
*/

with

loan_perf as (
    select * from {{ ref('int_loan_performance') }}
),

customers as (
    select customer_id, customer_type, full_name
    from {{ ref('stg_core_banking__customers') }}
),

branches as (
    select branch_id, branch_name, region_code, region_name
    from {{ ref('stg_core_banking__branches') }}
),

fx_rates as (
    select currency_code, try_rate
    from {{ ref('currency_codes') }}
),

loan_classification as (
    select bddk_group, bddk_group_desc, provision_rate_min
    from {{ ref('loan_classification_thresholds') }}
),

final as (
    select
        -- ── Keys ─────────────────────────────────────────
        {{ dbt_utils.generate_surrogate_key(['lp.loan_id']) }}
            as loan_key,
        lp.loan_id,
        lp.customer_id,
        c.full_name                             as customer_name,
        c.customer_type,

        -- ── Loan attributes ──────────────────────────────
        lp.loan_type,
        lp.currency,
        lp.interest_rate,
        lp.interest_type,
        lp.disbursement_date,
        lp.maturity_date,
        lp.last_payment_date,
        lp.status,

        -- ── Amounts ──────────────────────────────────────
        lp.principal_amount,
        lp.outstanding_principal,

        -- TRY equivalent
        case
            when lp.currency = 'TRY' then lp.outstanding_principal
            when f.try_rate > 0
            then lp.outstanding_principal * f.try_rate
            else lp.outstanding_principal
        end                                     as outstanding_principal_try,

        lp.collateral_value,
        lp.ltv_ratio,
        lp.collateral_coverage_pct,

        -- ── Performance ──────────────────────────────────
        lp.days_past_due,
        lp.bddk_group,
        lc.bddk_group_desc,
        lp.provision_rate,
        lp.provision_amount,
        lp.is_npl,
        lp.is_matured,
        lp.days_to_maturity,

        -- ── Payment stats ─────────────────────────────────
        lp.total_installment_count,
        lp.paid_installment_count,
        lp.overdue_installment_count,
        lp.total_scheduled_amount,
        lp.total_paid_amount,
        lp.total_overdue_amount,
        lp.total_late_interest,
        lp.max_days_late,
        lp.repayment_rate,

        -- ── Branch ───────────────────────────────────────
        lp.branch_id,
        b.branch_name,
        b.region_code,
        b.region_name,

        -- ── Reporting buckets ────────────────────────────
        case
            when lp.days_past_due = 0           then '0 DPD'
            when lp.days_past_due between 1 and 30   then '1-30 DPD'
            when lp.days_past_due between 31 and 60  then '31-60 DPD'
            when lp.days_past_due between 61 and 90  then '61-90 DPD'
            when lp.days_past_due > 90          then '90+ DPD'
            else 'UNKNOWN'
        end                                     as dpd_bucket,

        trunc(sysdate)                          as snapshot_date

    from loan_perf lp
    left join customers           c  on lp.customer_id = c.customer_id
    left join branches            b  on lp.branch_id   = b.branch_id
    left join fx_rates            f  on lp.currency    = f.currency_code
    left join loan_classification lc on lp.bddk_group  = lc.bddk_group
)

select * from final
