/*
  snap_customers
  ══════════════
  SCD Type 2 snapshot of the customer dimension.
  Tracks changes to key customer attributes over time —
  useful for historical analysis and audit trails.

  Captured change fields:
    - status (AKTIF → KAPALI, etc.)
    - customer_type (segment changes)
    - home_branch_id (branch transfers)
    - tc_id_masked (identity corrections, rare)
*/

{% snapshot snap_customers %}

{{
    config(
        target_schema = 'snapshots',
        unique_key    = 'customer_id',
        strategy      = 'timestamp',
        updated_at    = 'updated_at',
        invalidate_hard_deletes = true
    )
}}

select
    customer_key,
    customer_id,
    customer_type,
    tc_id_masked,
    tax_number,
    full_name,
    date_of_birth,
    registration_date,
    status,
    is_active,
    home_branch_id,
    updated_at

from {{ ref('stg_core_banking__customers') }}

{% endsnapshot %}
