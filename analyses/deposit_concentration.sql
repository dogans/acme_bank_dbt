/*
  Deposit Concentration Analysis (Mevduat Konsantrasyon Analizi)
  ══════════════════════════════════════════════════════════════
  Identifies deposit concentration risk by top depositors.
  Per BDDK liquidity guidelines, high concentration in top-20
  depositors is a liquidity risk indicator.
*/

with

deposits as (
    select
        a.customer_id,
        c.customer_type,
        c.full_name,
        c.value_segment,
        a.account_type,
        a.currency,
        a.balance                               as balance,
        -- Convert to TRY
        case
            when a.currency = 'TRY' then a.balance
            else a.balance * f.try_rate
        end                                     as balance_try
    from {{ ref('dim_accounts') }} a
    join {{ ref('dim_customers') }} c on a.customer_id = c.customer_id
    join {{ ref('currency_codes') }} f on a.currency = f.currency_code
    where a.account_type in ('DEMAND_DEPOSIT', 'TIME_DEPOSIT', 'SAVINGS')
      and a.is_active = 1
),

customer_totals as (
    select
        customer_id,
        customer_type,
        full_name,
        value_segment,
        round(sum(balance_try), 2)              as total_deposit_try
    from deposits
    group by customer_id, customer_type, full_name, value_segment
),

ranked as (
    select
        ct.*,
        rank() over (order by total_deposit_try desc)
                                                as deposit_rank,
        round(
            total_deposit_try
            / sum(total_deposit_try) over () * 100,
            6
        )                                       as share_of_total_pct,
        round(
            sum(total_deposit_try) over (
                order by total_deposit_try desc
                rows between unbounded preceding and current row
            )
            / sum(total_deposit_try) over () * 100,
            6
        )                                       as cumulative_share_pct
    from customer_totals ct
)

select *
from ranked
where deposit_rank <= 100   -- Top-100 depositors
order by deposit_rank
