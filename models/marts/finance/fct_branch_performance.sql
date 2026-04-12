/*
  fct_branch_performance
  ═══════════════════════
  Monthly branch scorecard combining deposit, loan, card,
  transaction, and NIM metrics for management reporting.

  Used by: Regional managers, branch network dashboard, ALCO committee.

  Grain: one row per (branch_id, snapshot_month)
*/

with

branches as (
    select branch_id, branch_name, region_code, region_name,
           province_code, open_date, status
    from {{ ref('stg_core_banking__branches') }}
    where is_active = 1
),

-- ── Deposits ──────────────────────────────────────────────────────────────
deposits as (
    select
        branch_id,
        count(case when is_active = 1 then 1 end)           as active_account_count,
        round(sum(balance), 2)                              as total_deposit_balance,
        round(sum(case when account_type = 'DEMAND_DEPOSIT'
                        then balance else 0 end), 2)        as demand_deposit_balance,
        round(sum(case when account_type = 'TIME_DEPOSIT'
                        then balance else 0 end), 2)        as time_deposit_balance,
        count(distinct customer_id)                         as deposit_customer_count
    from {{ ref('stg_core_banking__accounts') }}
    where currency = 'TRY'
    group by branch_id
),

-- ── Loans ─────────────────────────────────────────────────────────────────
loans as (
    select
        branch_id,
        count(*)                                            as total_loan_count,
        count(case when status = 'ACTIVE' then 1 end)      as active_loan_count,
        round(sum(outstanding_principal), 2)               as total_outstanding_try,
        round(sum(case when is_npl = 1
                       then outstanding_principal else 0 end), 2)
                                                            as npl_outstanding_try,
        round(sum(provision_amount), 2)                    as total_provisions_try,
        count(distinct customer_id)                        as loan_customer_count,
        round(avg(interest_rate), 4)                       as avg_interest_rate,
        -- NPL ratio
        case
            when sum(outstanding_principal) > 0
            then round(
                sum(case when is_npl = 1
                         then outstanding_principal else 0 end)
                / sum(outstanding_principal) * 100, 4
            )
            else 0
        end                                                 as npl_ratio_pct
    from {{ ref('stg_core_banking__loans') }}
    group by branch_id
),

-- ── Customers ─────────────────────────────────────────────────────────────
customers as (
    select
        home_branch_id                                      as branch_id,
        count(*)                                            as total_customer_count,
        count(case when is_active = 1 then 1 end)          as active_customer_count,
        count(case when customer_type = 'RETAIL'   then 1 end) as retail_count,
        count(case when customer_type = 'CORPORATE' then 1 end) as corporate_count,
        count(case when customer_type = 'SME'      then 1 end) as sme_count,
        -- New customers this month
        count(case when trunc(registration_date, 'MM') = trunc(sysdate, 'MM')
                   then 1 end)                              as new_customers_this_month
    from {{ ref('stg_core_banking__customers') }}
    group by home_branch_id
),

-- ── Transactions (last 30 days) ────────────────────────────────────────────
recent_txns as (
    select
        a.branch_id,
        count(t.transaction_id)                             as txn_count_30d,
        round(sum(abs(t.amount_try)), 2)                   as txn_volume_30d_try,
        count(case when t.channel = 'MOBILE'   then 1 end) as mobile_txn_30d,
        count(case when t.channel = 'INTERNET' then 1 end) as internet_txn_30d,
        count(case when t.channel = 'BRANCH'   then 1 end) as branch_txn_30d,
        count(case when t.channel = 'ATM'      then 1 end) as atm_txn_30d
    from {{ ref('stg_core_banking__transactions') }} t
    join {{ ref('stg_core_banking__accounts') }} a
        on t.account_id = a.account_id
    where t.transaction_date >= trunc(sysdate) - 30
    group by a.branch_id
),

final as (
    select
        b.branch_id,
        b.branch_name,
        b.region_code,
        b.region_name,
        b.province_code,
        b.open_date,
        trunc(sysdate, 'MM')                                as snapshot_month,

        -- ── Customer counts ──────────────────────────────
        nvl(c.total_customer_count, 0)                      as total_customer_count,
        nvl(c.active_customer_count, 0)                     as active_customer_count,
        nvl(c.new_customers_this_month, 0)                  as new_customers_this_month,
        nvl(c.retail_count, 0)                              as retail_customer_count,
        nvl(c.corporate_count, 0)                           as corporate_customer_count,
        nvl(c.sme_count, 0)                                 as sme_customer_count,

        -- ── Deposits ─────────────────────────────────────
        nvl(d.active_account_count, 0)                      as active_account_count,
        nvl(d.total_deposit_balance, 0)                     as total_deposit_balance_try,
        nvl(d.demand_deposit_balance, 0)                    as demand_deposit_try,
        nvl(d.time_deposit_balance, 0)                      as time_deposit_try,

        -- ── Loans ────────────────────────────────────────
        nvl(l.active_loan_count, 0)                         as active_loan_count,
        nvl(l.total_outstanding_try, 0)                     as total_loan_outstanding_try,
        nvl(l.npl_outstanding_try, 0)                       as npl_outstanding_try,
        nvl(l.total_provisions_try, 0)                      as total_provisions_try,
        nvl(l.npl_ratio_pct, 0)                             as npl_ratio_pct,
        nvl(l.avg_interest_rate, 0)                         as avg_loan_interest_rate,

        -- Loan-to-Deposit ratio
        case
            when nvl(d.total_deposit_balance, 0) > 0
            then round(
                nvl(l.total_outstanding_try, 0)
                / d.total_deposit_balance * 100, 2
            )
            else null
        end                                                 as loan_to_deposit_ratio_pct,

        -- ── Transactions ─────────────────────────────────
        nvl(rt.txn_count_30d, 0)                            as txn_count_30d,
        nvl(rt.txn_volume_30d_try, 0)                       as txn_volume_30d_try,
        nvl(rt.mobile_txn_30d, 0)                           as mobile_txn_30d,
        nvl(rt.internet_txn_30d, 0)                         as internet_txn_30d,
        nvl(rt.branch_txn_30d, 0)                           as branch_txn_30d,
        nvl(rt.atm_txn_30d, 0)                              as atm_txn_30d,

        -- Digital share of transactions
        case
            when nvl(rt.txn_count_30d, 0) > 0
            then round(
                (nvl(rt.mobile_txn_30d, 0) + nvl(rt.internet_txn_30d, 0))
                / rt.txn_count_30d * 100, 2
            )
            else 0
        end                                                 as digital_txn_share_pct,

        trunc(sysdate)                                      as snapshot_date

    from branches b
    left join deposits    d  on b.branch_id = d.branch_id
    left join loans       l  on b.branch_id = l.branch_id
    left join customers   c  on b.branch_id = c.branch_id
    left join recent_txns rt on b.branch_id = rt.branch_id
)

select * from final
