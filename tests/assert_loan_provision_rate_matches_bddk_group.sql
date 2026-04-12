/*
  assert_loan_provision_rate_matches_bddk_group
  ══════════════════════════════════════════════
  Validates that the provision rate applied to each loan is at least
  the minimum required for its BDDK group per the regulation:
    Group 3 → min 20%
    Group 4 → min 50%
    Group 5 → 100%

  Returns violating rows (test fails if any rows returned).
*/

with thresholds as (
    select bddk_group, provision_rate as min_provision_rate
    from {{ ref('loan_classification_thresholds') }}
),

loans as (
    select loan_id, bddk_group, provision_rate
    from {{ ref('stg_core_banking__loans') }}
    where is_npl = 1
      and status != 'CLOSED'
)

select
    l.loan_id,
    l.bddk_group,
    l.provision_rate,
    t.min_provision_rate
from loans l
join thresholds t on l.bddk_group = t.bddk_group
where l.provision_rate < t.min_provision_rate
