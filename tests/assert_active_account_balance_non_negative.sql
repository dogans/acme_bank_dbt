/*
  assert_active_account_balance_non_negative
  ══════════════════════════════════════════
  Active accounts must never have a negative available balance.
  A negative balance would indicate a data quality issue in the
  CBS replica or an unprocessed debit transaction.

  Returns rows that violate the rule (test fails if any rows returned).
*/

select
    account_id,
    account_number,
    account_type,
    currency,
    balance,
    blocked_amount,
    available_balance,
    status
from {{ ref('stg_core_banking__accounts') }}
where is_active = 1
  and available_balance < 0
  -- Overdraft accounts (if any) would be excluded here; none in scope
