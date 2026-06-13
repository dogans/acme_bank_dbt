/*
  fct_customer_transactions
  ══════════════════════════
  Customer-level daily transaction fact.
  Joins account → customer so analysts can roll up
  transaction activity at the customer level.

  Grain: one row per (customer_id, account_id, transaction_date)
*/

{{
  config(
    materialized         = 'incremental',
    unique_key           = ['customer_id', 'account_id', 'transaction_date'],
    incremental_strategy = var('incremental_strategy'),
    on_schema_change     = 'sync_all_columns'
  )
}}

with

daily_txn as (
    select * from {{ ref('int_transaction_daily_summary') }}

    {% if is_incremental() %}
    -- 3-day lookback so late-posted transactions still get merged
    where transaction_date > (
        select {{ add_days('max(transaction_date)', -3) }} from {{ this }}
    )
    {% endif %}
),

accounts as (
    select
        account_id,
        customer_id,
        account_type,
        currency,
        branch_id
    from {{ ref('stg_core_banking__accounts') }}
),

final as (
    select
        a.customer_id,
        d.account_id,
        d.transaction_date,
        a.account_type,
        a.currency,
        a.branch_id,

        d.transaction_count,
        d.debit_count,
        d.credit_count,
        d.total_debit_try,
        d.total_credit_try,
        d.net_flow_try,

        -- Channel breakdown
        d.atm_txn_count,
        d.internet_txn_count,
        d.mobile_txn_count,
        d.branch_txn_count,

        -- Payment type breakdown
        d.eft_count,
        d.fast_count,
        d.swift_count,

        -- Digital transaction share
        case
            when d.transaction_count > 0
            then round(
                (d.internet_txn_count + d.mobile_txn_count)
                / d.transaction_count * 100,
                2
            )
            else 0
        end                                         as digital_share_pct

    from daily_txn d
    inner join accounts a on d.account_id = a.account_id
)

select * from final
