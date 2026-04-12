/*
  int_customer_accounts
  ═════════════════════
  Aggregates account data to the customer level.
  All FX balances are converted to TRY at a static rate stored in
  the ref_data.currency_codes seed (updated daily by Finance).

  Grain: one row per customer
*/

with

accounts as (
    select * from {{ ref('stg_core_banking__accounts') }}
),

-- FX conversion rates from reference data seed
fx_rates as (
    select
        currency_code,
        try_rate
    from {{ ref('currency_codes') }}
),

accounts_try as (
    select
        a.customer_id,
        a.account_id,
        a.account_type,
        a.status,
        a.is_active,
        a.currency,
        a.balance,
        a.available_balance,
        -- Convert all balances to TRY
        case
            when a.currency = 'TRY' then a.balance
            when f.try_rate > 0     then a.balance * f.try_rate
            else null
        end                                     as balance_try,
        case
            when a.currency = 'TRY' then a.available_balance
            when f.try_rate > 0     then a.available_balance * f.try_rate
            else null
        end                                     as available_balance_try
    from accounts a
    left join fx_rates f on a.currency = f.currency_code
),

customer_summary as (
    select
        customer_id,

        -- ── Counts ───────────────────────────────────────
        count(*)                                as total_account_count,
        count(case when is_active = 1 then 1 end)
                                                as active_account_count,

        -- ── Total balances ───────────────────────────────
        round(sum(balance_try), 2)              as total_balance_try,
        round(sum(available_balance_try), 2)    as total_available_balance_try,

        -- ── By account type ──────────────────────────────
        round(sum(case when account_type = 'DEMAND_DEPOSIT'
                  then balance_try else 0 end), 2)
                                                as demand_deposit_balance_try,
        round(sum(case when account_type = 'TIME_DEPOSIT'
                  then balance_try else 0 end), 2)
                                                as time_deposit_balance_try,
        round(sum(case when account_type = 'SAVINGS'
                  then balance_try else 0 end), 2)
                                                as savings_balance_try,
        round(sum(case when account_type = 'FOREIGN_CURRENCY'
                  then balance_try else 0 end), 2)
                                                as fx_balance_try,
        round(sum(case when account_type = 'GOLD'
                  then balance_try else 0 end), 2)
                                                as gold_balance_try,

        -- ── Has-type flags ────────────────────────────────
        max(case when account_type = 'DEMAND_DEPOSIT'
                  and is_active = 1 then 1 else 0 end)
                                                as has_demand_deposit,
        max(case when account_type = 'TIME_DEPOSIT'
                  and is_active = 1 then 1 else 0 end)
                                                as has_time_deposit,
        max(case when account_type = 'FOREIGN_CURRENCY'
                  and is_active = 1 then 1 else 0 end)
                                                as has_fx_account,
        max(case when account_type = 'INVESTMENT'
                  and is_active = 1 then 1 else 0 end)
                                                as has_investment_account

    from accounts_try
    group by customer_id
)

select * from customer_summary
