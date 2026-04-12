/*
  snap_loan_status
  ════════════════
  SCD Type 2 snapshot of loan status and BDDK classification.
  Tracks reclassification events (e.g. Group 1 → Group 3 = NPL event).
  Critical for regulatory audit trails and NPL vintage analysis.

  Captured change fields:
    - status
    - bddk_group (reclassification)
    - days_past_due
    - outstanding_principal
    - provision_rate
*/

{% snapshot snap_loan_status %}

{{
    config(
        target_schema = 'snapshots',
        unique_key    = 'loan_id',
        strategy      = 'timestamp',
        updated_at    = 'updated_at',
        invalidate_hard_deletes = true
    )
}}

select
    loan_key,
    loan_id,
    customer_id,
    loan_type,
    currency,
    principal_amount,
    outstanding_principal,
    interest_rate,
    maturity_date,
    days_past_due,
    bddk_group,
    provision_rate,
    provision_amount,
    status,
    is_npl,
    branch_id,
    updated_at

from {{ ref('stg_core_banking__loans') }}

{% endsnapshot %}
