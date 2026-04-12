/*
  int_transaction_daily_summary
  ══════════════════════════════
  Aggregates transactions per account per day.
  FX amounts converted to TRY for consistent aggregation.

  Grain: one row per (account_id, transaction_date)
*/

with

txns as (
    select * from {{ ref('stg_core_banking__transactions') }}
    where status is null    -- no explicit status column; filter out non-settled
       or 1 = 1             -- include all
),

fx_rates as (
    select currency_code, try_rate
    from {{ ref('currency_codes') }}
),

txns_try as (
    select
        t.account_id,
        t.transaction_date,
        t.transaction_type,
        t.channel,
        t.is_debit,
        t.is_credit,
        t.amount,
        t.currency,
        -- Use pre-computed TRY equivalent if available, else convert
        case
            when t.currency = 'TRY' then t.amount
            when t.amount_try is not null then t.amount_try
            when f.try_rate > 0 then t.amount * f.try_rate
            else t.amount
        end                                     as amount_try
    from txns t
    left join fx_rates f on t.currency = f.currency_code
),

daily as (
    select
        account_id,
        transaction_date,

        -- ── Volume ───────────────────────────────────────
        count(*)                                as transaction_count,
        count(case when is_debit  = 1 then 1 end) as debit_count,
        count(case when is_credit = 1 then 1 end) as credit_count,

        -- ── Amounts (TRY) ─────────────────────────────────
        round(sum(case when is_debit  = 1
                       then abs(amount_try) else 0 end), 2)
                                                as total_debit_try,
        round(sum(case when is_credit = 1
                       then abs(amount_try) else 0 end), 2)
                                                as total_credit_try,
        round(sum(amount_try), 2)               as net_flow_try,

        -- ── By channel ───────────────────────────────────
        count(case when channel = 'ATM'      then 1 end) as atm_txn_count,
        count(case when channel = 'INTERNET' then 1 end) as internet_txn_count,
        count(case when channel = 'MOBILE'   then 1 end) as mobile_txn_count,
        count(case when channel = 'BRANCH'   then 1 end) as branch_txn_count,

        -- ── EFT / FAST / SWIFT ───────────────────────────
        count(case when transaction_type = 'EFT'   then 1 end) as eft_count,
        count(case when transaction_type = 'FAST'  then 1 end) as fast_count,
        count(case when transaction_type = 'SWIFT' then 1 end) as swift_count

    from txns_try
    group by account_id, transaction_date
)

select * from daily
