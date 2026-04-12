/*
  assert_npl_customer_flag_consistent
  ═════════════════════════════════════
  dim_customers.is_npl_customer must be 1 for any customer
  who has at least one active NPL loan in stg_core_banking__loans.

  Returns customers where the flag is inconsistent.
*/

with npl_customers_actual as (
    select distinct customer_id
    from {{ ref('stg_core_banking__loans') }}
    where is_npl = 1
      and status != 'CLOSED'
),

dim_check as (
    select customer_id, is_npl_customer
    from {{ ref('dim_customers') }}
)

-- Customers who have NPL loans but flag says 0
select
    d.customer_id,
    d.is_npl_customer,
    'MISSING_NPL_FLAG'          as issue_type
from dim_check d
join npl_customers_actual n on d.customer_id = n.customer_id
where d.is_npl_customer = 0

union all

-- Customers flagged as NPL but have no active NPL loans
select
    d.customer_id,
    d.is_npl_customer,
    'STALE_NPL_FLAG'            as issue_type
from dim_check d
left join npl_customers_actual n on d.customer_id = n.customer_id
where d.is_npl_customer = 1
  and n.customer_id is null
