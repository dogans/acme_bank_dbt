/*
  int_loan_performance
  ════════════════════
  Computes repayment metrics for each loan by aggregating
  the payment schedule/actuals from stg_core_banking__loan_payments.

  Grain: one row per loan
*/

with

loans as (
    select * from {{ ref('stg_core_banking__loans') }}
),

payments as (
    select * from {{ ref('stg_core_banking__loan_payments') }}
),

payment_stats as (
    select
        loan_id,
        count(*)                                as total_installment_count,
        count(case when payment_status = 'PAID'
                   then 1 end)                  as paid_installment_count,
        count(case when payment_status = 'PENDING'
                   then 1 end)                  as pending_installment_count,
        count(case when payment_status in ('OVERDUE', 'PARTIAL')
                   then 1 end)                  as overdue_installment_count,
        sum(scheduled_amount)                   as total_scheduled_amount,
        sum(nvl(paid_amount, 0))                as total_paid_amount,
        sum(case when payment_status in ('OVERDUE', 'PARTIAL')
                 then nvl(unpaid_amount, 0)
                 else 0 end)                    as total_overdue_amount,
        sum(late_interest)                      as total_late_interest,
        max(nvl(days_late, 0))                  as max_days_late
    from payments
    group by loan_id
),

combined as (
    select
        l.loan_id,
        l.customer_id,
        l.loan_type,
        l.principal_amount,
        l.outstanding_principal,
        l.interest_rate,
        l.interest_type,
        l.maturity_date,
        l.disbursement_date,
        l.days_past_due,
        l.bddk_group,
        l.provision_rate,
        l.provision_amount,
        l.collateral_value,
        l.currency,
        l.branch_id,
        l.status,
        l.is_npl,

        -- Payment stats (with safe nulls if no payments yet)
        nvl(ps.total_installment_count, 0)      as total_installment_count,
        nvl(ps.paid_installment_count, 0)       as paid_installment_count,
        nvl(ps.pending_installment_count, 0)    as pending_installment_count,
        nvl(ps.overdue_installment_count, 0)    as overdue_installment_count,
        nvl(ps.total_scheduled_amount, 0)       as total_scheduled_amount,
        nvl(ps.total_paid_amount, 0)            as total_paid_amount,
        nvl(ps.total_overdue_amount, 0)         as total_overdue_amount,
        nvl(ps.total_late_interest, 0)          as total_late_interest,
        nvl(ps.max_days_late, 0)                as max_days_late,

        -- Repayment rate (0–1; NULL if nothing scheduled)
        case
            when nvl(ps.total_scheduled_amount, 0) > 0
            then round(
                ps.total_paid_amount / ps.total_scheduled_amount,
                4
            )
            else null
        end                                     as repayment_rate,

        -- Coverage: collateral vs. outstanding principal
        case
            when nvl(l.outstanding_principal, 0) > 0
                 and nvl(l.collateral_value, 0) > 0
            then round(
                l.collateral_value / l.outstanding_principal * 100,
                2
            )
            else null
        end                                     as collateral_coverage_pct

    from loans l
    left join payment_stats ps on l.loan_id = ps.loan_id
)

select * from combined
