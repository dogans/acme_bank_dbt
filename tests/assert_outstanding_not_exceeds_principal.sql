/*
  assert_outstanding_not_exceeds_principal
  ═════════════════════════════════════════
  Outstanding principal should never exceed the original principal
  for standard loan types (excluding revolving credit which can
  have draws up to a limit).

  Returns violating rows (test fails if any rows returned).
*/

select
    loan_id,
    customer_id,
    loan_type,
    principal_amount,
    outstanding_principal
from {{ ref('stg_core_banking__loans') }}
where loan_type not in ('REVOLVING', 'LETTER_OF_CREDIT')
  and status != 'CLOSED'
  and outstanding_principal > principal_amount * 1.01  -- 1% tolerance for fees
