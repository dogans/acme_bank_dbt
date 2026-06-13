/*
  dim_customers
  ═════════════
  Master customer dimension enriched with:
    - Branch / region info
    - Account aggregates (from int_customer_accounts)
    - Loan exposure and NPL flag
    - Risk profile (score, class)

  Grain: one row per customer
*/

with

customers as (
    select * from {{ ref('stg_core_banking__customers') }}
),

branches as (
    select
        branch_id,
        branch_name,
        region_code,
        region_name,
        province_code
    from {{ ref('stg_core_banking__branches') }}
),

account_summary as (
    select * from {{ ref('int_customer_accounts') }}
),

loan_summary as (
    select
        customer_id,
        count(*)                                    as total_loan_count,
        count(case when status = 'ACTIVE' then 1 end)
                                                    as active_loan_count,
        sum(outstanding_principal)                  as total_loan_exposure_try,
        sum(provision_amount)                       as total_provisions_try,
        max(is_npl)                                 as is_npl_customer,
        max(bddk_group)                             as worst_bddk_group
    from {{ ref('stg_core_banking__loans') }}
    group by customer_id
),

risk as (
    select
        customer_id,
        kkb_score,
        internal_score,
        risk_class,
        pd_rate,
        composite_risk_score
    from {{ ref('int_customer_risk_profile') }}
),

card_summary as (
    select
        customer_id,
        count(case when is_active = 1 then 1 end)   as active_card_count,
        sum(credit_limit)                           as total_credit_card_limit
    from {{ ref('stg_card_system__credit_cards') }}
    group by customer_id
),

final as (
    select
        -- ── Keys ─────────────────────────────────────────
        c.customer_key,
        c.customer_id,

        -- ── Customer attributes ──────────────────────────
        c.customer_type,
        c.first_name,
        c.last_name,
        c.full_name,
        c.tc_id_masked,
        c.tax_number,
        c.date_of_birth,
        c.registration_date,
        c.status,
        c.is_active,
        c.customer_age_years,
        c.years_as_customer,

        -- ── Branch ───────────────────────────────────────
        c.home_branch_id,
        b.branch_name                               as home_branch_name,
        b.region_code,
        b.region_name,
        b.province_code,

        -- ── Deposits ─────────────────────────────────────
        coalesce(a.total_account_count, 0)               as total_account_count,
        coalesce(a.active_account_count, 0)              as active_account_count,
        coalesce(a.total_balance_try, 0)                 as total_balance_try,
        coalesce(a.demand_deposit_balance_try, 0)        as demand_deposit_balance_try,
        coalesce(a.time_deposit_balance_try, 0)          as time_deposit_balance_try,
        coalesce(a.has_demand_deposit, 0)                as has_demand_deposit,
        coalesce(a.has_time_deposit, 0)                  as has_time_deposit,
        coalesce(a.has_fx_account, 0)                    as has_fx_account,

        -- ── Loans ────────────────────────────────────────
        coalesce(l.total_loan_count, 0)                  as total_loan_count,
        coalesce(l.active_loan_count, 0)                 as active_loan_count,
        coalesce(l.total_loan_exposure_try, 0)           as total_loan_exposure_try,
        coalesce(l.total_provisions_try, 0)              as total_provisions_try,
        coalesce(l.is_npl_customer, 0)                   as is_npl_customer,
        coalesce(l.worst_bddk_group, 1)                  as worst_bddk_group,

        -- ── Cards ────────────────────────────────────────
        coalesce(cd.active_card_count, 0)                as active_card_count,
        coalesce(cd.total_credit_card_limit, 0)          as total_credit_card_limit,

        -- ── Risk ─────────────────────────────────────────
        r.kkb_score,
        r.internal_score,
        r.risk_class,
        r.pd_rate,
        r.composite_risk_score,

        -- ── Customer value segment ───────────────────────
        case
            when coalesce(a.total_balance_try, 0) >= 1000000
                 or coalesce(l.total_loan_exposure_try, 0) >= 5000000
            then 'PREMIUM'
            when coalesce(a.total_balance_try, 0) >= 100000
                 or coalesce(l.total_loan_exposure_try, 0) >= 500000
            then 'AFFLUENT'
            when coalesce(a.total_balance_try, 0) >= 10000
            then 'MASS_AFFLUENT'
            else 'MASS'
        end                                         as value_segment,

        -- ── Digital adoption ─────────────────────────────
        coalesce(a.has_investment_account, 0)            as has_investment_account,

        c.updated_at

    from customers c
    left join branches       b  on c.home_branch_id = b.branch_id
    left join account_summary a  on c.customer_id   = a.customer_id
    left join loan_summary    l  on c.customer_id   = l.customer_id
    left join risk            r  on c.customer_id   = r.customer_id
    left join card_summary    cd on c.customer_id   = cd.customer_id
)

select * from final
