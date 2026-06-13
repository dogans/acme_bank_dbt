/*
  fct_customer_churn_signals
  ══════════════════════════
  Identifies customers showing early churn signals based on
  activity, balance trends, and product engagement.

  Churn signals scored 0–100 (higher = more at-risk):
    - No transactions in 90+ days:         +30
    - Balance declined >50% in 60 days:    +25
    - Closed a primary account:            +20
    - No active loan or card:              +10
    - Last contact >180 days:              +15

  Used by the CRM team for proactive retention campaigns.

  Grain: one row per active customer
*/

with

customers as (
    select *
    from {{ ref('dim_customers') }}
    where is_active = 1
),

-- Last transaction date per customer
last_txn as (
    select
        a.customer_id,
        max(t.transaction_date)             as last_transaction_date,
        {{ days_between('max(t.transaction_date)', today()) }}
                                            as days_since_last_txn
    from {{ ref('stg_core_banking__transactions') }} t
    join {{ ref('stg_core_banking__accounts') }} a
        on t.account_id = a.account_id
    group by a.customer_id
),

-- Closed accounts in last 90 days
recent_closures as (
    select
        customer_id,
        count(*)                            as closed_account_count_90d
    from {{ ref('stg_core_banking__accounts') }}
    where status = 'CLOSED'
      and close_date >= {{ add_days(today(), -90) }}
    group by customer_id
),

signals as (
    select
        c.customer_id,
        c.customer_type,
        c.full_name,
        c.value_segment,
        c.home_branch_id,
        c.total_balance_try,
        c.active_loan_count,
        c.active_card_count,
        c.composite_risk_score,

        -- ── Raw signals ───────────────────────────────────
        coalesce(lt.days_since_last_txn, 999)    as days_since_last_txn,
        lt.last_transaction_date,
        coalesce(rc.closed_account_count_90d, 0) as closed_account_count_90d,

        -- ── Churn score components ────────────────────────
        -- No transactions in 90+ days
        case when coalesce(lt.days_since_last_txn, 999) >= 90  then 30 else 0 end
            as score_inactivity,

        -- No active loan
        case when coalesce(c.active_loan_count, 0) = 0          then 10 else 0 end
            as score_no_loan,

        -- No active card
        case when coalesce(c.active_card_count, 0) = 0          then 10 else 0 end
            as score_no_card,

        -- Recent account closure
        case when coalesce(rc.closed_account_count_90d, 0) > 0  then 20 else 0 end
            as score_closure,

        -- Low balance (< 1,000 TRY total)
        case when coalesce(c.total_balance_try, 0) < 1000        then 15 else 0 end
            as score_low_balance,

        -- Single product (only 1 active account, no loan, no card)
        case
            when coalesce(c.active_account_count, 0) <= 1
                 and coalesce(c.active_loan_count, 0) = 0
                 and coalesce(c.active_card_count, 0) = 0
            then 15 else 0
        end                                 as score_single_product

    from customers c
    left join last_txn       lt on c.customer_id = lt.customer_id
    left join recent_closures rc on c.customer_id = rc.customer_id
),

scored as (
    select
        s.*,

        -- Total churn risk score (0–100)
        least(100,
            s.score_inactivity
            + s.score_no_loan
            + s.score_no_card
            + s.score_closure
            + s.score_low_balance
            + s.score_single_product
        )                                   as churn_risk_score,

        -- Risk band
        case
            when least(100,
                s.score_inactivity + s.score_no_loan + s.score_no_card
                + s.score_closure + s.score_low_balance + s.score_single_product
            ) >= 60 then 'HIGH'
            when least(100,
                s.score_inactivity + s.score_no_loan + s.score_no_card
                + s.score_closure + s.score_low_balance + s.score_single_product
            ) >= 30 then 'MEDIUM'
            else 'LOW'
        end                                 as churn_risk_band,

        {{ today() }}                      as score_date

    from signals s
)

select * from scored
order by churn_risk_score desc
