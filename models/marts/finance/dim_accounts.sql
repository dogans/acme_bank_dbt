/*
  dim_accounts
  ════════════
  Account dimension enriched with customer type and branch info.
  Grain: one row per account
*/

with

accounts as (
    select * from {{ ref('stg_core_banking__accounts') }}
),

customers as (
    select customer_id, customer_type, full_name
    from {{ ref('stg_core_banking__customers') }}
),

branches as (
    select branch_id, branch_name, region_code, region_name, province_code
    from {{ ref('stg_core_banking__branches') }}
),

final as (
    select
        a.account_key,
        a.account_id,
        a.account_number,
        a.customer_id,
        c.full_name                             as customer_name,
        c.customer_type,
        a.account_type,
        a.currency,
        a.balance,
        a.blocked_amount,
        a.available_balance,
        a.open_date,
        a.close_date,
        a.status,
        a.is_active,
        a.branch_id,
        b.branch_name,
        b.region_code,
        b.region_name,
        b.province_code,
        a.updated_at
    from accounts a
    left join customers c on a.customer_id = c.customer_id
    left join branches  b on a.branch_id   = b.branch_id
)

select * from final
