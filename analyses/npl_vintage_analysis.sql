/*
  NPL Vintage Analysis (Takibe Düşme Analizi)
  ════════════════════════════════════════════
  Tracks when loans originated (vintage) vs. when they became NPL.
  Useful for assessing underwriting quality by origination cohort.

  Run with: dbt compile --select analyses/npl_vintage_analysis
  Then execute the compiled SQL in your BI tool or Oracle SQL client.
*/

with

loan_history as (
    select
        loan_id,
        customer_id,
        loan_type,
        principal_amount,
        currency,
        disbursement_date,
        to_char(disbursement_date, 'YYYY-MM')   as origination_month,
        to_char(disbursement_date, 'YYYY')      as origination_year,
        to_char(disbursement_date, 'Q')         as origination_quarter,
        bddk_group,
        is_npl,
        days_past_due,
        status
    from {{ ref('stg_core_banking__loans') }}
),

npl_events as (
    -- Use snapshot to find when loans crossed into NPL territory
    select
        loan_id,
        min(dbt_valid_from)                     as first_npl_date
    from {{ ref('snap_loan_status') }}
    where is_npl = 1
    group by loan_id
),

vintage as (
    select
        lh.origination_year,
        lh.origination_month,
        lh.loan_type,

        count(*)                                as total_loans,
        count(case when lh.is_npl = 1 then 1 end)
                                                as npl_loans,
        round(
            count(case when lh.is_npl = 1 then 1 end)
            / count(*) * 100,
            4
        )                                       as npl_rate_pct,

        -- Months to NPL (time from origination to first NPL event)
        round(
            avg(
                case when ne.first_npl_date is not null
                     then months_between(
                         ne.first_npl_date,
                         lh.disbursement_date
                     )
                     else null end
            ),
            2
        )                                       as avg_months_to_npl,

        sum(lh.principal_amount)                as total_principal,
        sum(case when lh.is_npl = 1
                 then lh.principal_amount
                 else 0 end)                    as npl_principal

    from loan_history lh
    left join npl_events ne on lh.loan_id = ne.loan_id
    group by
        lh.origination_year,
        lh.origination_month,
        lh.loan_type
)

select *
from vintage
order by origination_year desc, origination_month desc, loan_type
