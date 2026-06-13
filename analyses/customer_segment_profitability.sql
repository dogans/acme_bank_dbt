/*
  Customer Segment Profitability (Müşteri Segment Kârlılığı)
  ══════════════════════════════════════════════════════════
  Estimates revenue and risk cost per customer value segment.

  Revenue proxy    = loan interest income + card fee income
  Risk cost proxy  = expected loss (PD × LGD × EAD)
  Deposit cost     = time deposit balance × avg market rate (simplified)

  Run: dbt compile --select analyses/customer_segment_profitability
*/

with

customers as (
    select
        customer_id,
        customer_type,
        value_segment,
        years_as_customer,
        total_balance_try,
        total_loan_exposure_try,
        total_provisions_try,
        active_loan_count,
        active_card_count,
        is_npl_customer,
        composite_risk_score
    from {{ ref('dim_customers') }}
    where is_active = 1
),

risk as (
    select
        customer_id,
        total_expected_loss_try,
        pd_rate,
        lgd_rate
    from {{ ref('int_customer_risk_profile') }}
),

-- Simplified revenue estimate from loan portfolio
loan_revenue as (
    select
        customer_id,
        round(sum(
            outstanding_principal * interest_rate / 100 / 12
        ), 2)                               as monthly_interest_income_est_try
    from {{ ref('stg_core_banking__loans') }}
    where status = 'ACTIVE'
    group by customer_id
),

segment_summary as (
    select
        c.customer_type,
        c.value_segment,

        count(*)                            as customer_count,

        -- Portfolio
        round(avg(c.total_balance_try), 2)  as avg_deposit_try,
        round(avg(c.total_loan_exposure_try), 2) as avg_loan_try,
        round(sum(c.total_loan_exposure_try), 2) as total_loan_try,

        -- Revenue
        round(avg(coalesce(lr.monthly_interest_income_est_try, 0)), 2)
                                            as avg_monthly_interest_income_try,

        -- Risk
        round(avg(coalesce(r.total_expected_loss_try, 0)), 2)
                                            as avg_expected_loss_try,
        round(sum(coalesce(r.total_expected_loss_try, 0)), 2)
                                            as total_expected_loss_try,

        -- NPL rate
        round(
            count(case when c.is_npl_customer = 1 then 1 end)
            / count(*) * 100, 4
        )                                   as npl_customer_rate_pct,

        -- Risk score
        round(avg(c.composite_risk_score), 2) as avg_composite_risk_score,

        -- Tenure
        round(avg(c.years_as_customer), 2)  as avg_years_as_customer,

        -- Product adoption
        round(avg(c.active_loan_count), 2)  as avg_loan_count,
        round(avg(c.active_card_count), 2)  as avg_card_count

    from customers c
    left join risk       r  on c.customer_id = r.customer_id
    left join loan_revenue lr on c.customer_id = lr.customer_id
    group by c.customer_type, c.value_segment
)

select *
from segment_summary
order by
    case value_segment
        when 'PREMIUM'      then 1
        when 'AFFLUENT'     then 2
        when 'MASS_AFFLUENT' then 3
        when 'MASS'         then 4
        else 5
    end,
    customer_type
