/*
  fct_transactions
  ════════════════
  Full transaction fact. Incremental merge on transaction_id.
  Enriched with customer_id and branch_id from the account dimension.

  Grain: one row per transaction
*/

{{
  config(
    materialized         = 'incremental',
    unique_key           = 'transaction_id',
    incremental_strategy = var('incremental_strategy'),
    on_schema_change     = 'sync_all_columns',
    tags                 = ['incremental', 'finance', 'high_volume']
  )
}}

with

txns as (
    select * from {{ ref('stg_core_banking__transactions') }}

    {% if is_incremental() %}
    -- 1-hour lookback to catch late-arriving rows with equal/earlier timestamps
    where updated_at > (
        select {{ dbt.dateadd('hour', -1, 'max(updated_at)') }} from {{ this }}
    )
    {% endif %}
),

accounts as (
    select account_id, customer_id, account_type, currency, branch_id
    from {{ ref('stg_core_banking__accounts') }}
),

branches as (
    select branch_id, branch_name, region_code
    from {{ ref('stg_core_banking__branches') }}
),

final as (
    select
        t.transaction_key,
        t.transaction_id,
        t.account_id,
        a.customer_id,
        a.account_type,
        a.branch_id,
        b.branch_name,
        b.region_code,

        t.transaction_type,
        t.transaction_date,
        t.value_date,
        t.amount,
        t.currency,
        t.amount_try,
        t.description,
        t.counterpart_account_no,
        t.channel,
        t.is_debit,
        t.is_credit,

        -- Absolute TRY amount for easy aggregation
        abs(coalesce(t.amount_try, t.amount))        as abs_amount_try,

        -- Month and quarter for partitioned aggregation
        {{ month_start("t.transaction_date") }}         as transaction_month,
        {{ quarter_start("t.transaction_date") }}          as transaction_quarter,
        {{ year_of("t.transaction_date") }}     as transaction_year,

        t.updated_at

    from txns t
    left join accounts a on t.account_id = a.account_id
    left join branches b on a.branch_id  = b.branch_id
)

select * from final
