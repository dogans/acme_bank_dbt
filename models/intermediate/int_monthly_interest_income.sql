/*
  int_monthly_interest_income
  ════════════════════════════
  Estimates monthly interest income and interest expense per account,
  used upstream for Net Interest Margin (NIM) calculations.

  Interest income  = interest-type transactions credited to the bank
  Interest expense = interest paid out to deposit accounts

  Grain: one row per (account_id, transaction_month)
*/

with

txns as (
    select
        account_id,
        transaction_type,
        transaction_date,
        {{ month_start("transaction_date") }}       as transaction_month,
        amount_try,
        is_credit,
        is_debit
    from {{ ref('stg_core_banking__transactions') }}
    where transaction_type in ('FAIZ', 'KOMISYON', 'MASRAF')
),

accounts as (
    select account_id, account_type, customer_id, branch_id
    from {{ ref('stg_core_banking__accounts') }}
),

monthly as (
    select
        t.account_id,
        a.account_type,
        a.customer_id,
        a.branch_id,
        t.transaction_month,

        -- Interest income (bank earns — loan interest received)
        round(sum(case
            when t.transaction_type = 'FAIZ'
                 and a.account_type not in ('DEMAND_DEPOSIT','TIME_DEPOSIT','SAVINGS')
                 and t.is_credit = 1
            then abs(t.amount_try)
            else 0
        end), 2)                            as interest_income_try,

        -- Interest expense (bank pays — deposit interest paid out)
        round(sum(case
            when t.transaction_type = 'FAIZ'
                 and a.account_type in ('DEMAND_DEPOSIT','TIME_DEPOSIT','SAVINGS')
                 and t.is_debit = 1
            then abs(t.amount_try)
            else 0
        end), 2)                            as interest_expense_try,

        -- Fee and commission income
        round(sum(case
            when t.transaction_type in ('KOMISYON','MASRAF')
                 and t.is_credit = 1
            then abs(t.amount_try)
            else 0
        end), 2)                            as fee_income_try,

        -- Net interest income (income minus expense)
        round(
            sum(case
                when t.transaction_type = 'FAIZ'
                     and a.account_type not in ('DEMAND_DEPOSIT','TIME_DEPOSIT','SAVINGS')
                     and t.is_credit = 1
                then abs(t.amount_try) else 0
            end)
            - sum(case
                when t.transaction_type = 'FAIZ'
                     and a.account_type in ('DEMAND_DEPOSIT','TIME_DEPOSIT','SAVINGS')
                     and t.is_debit = 1
                then abs(t.amount_try) else 0
            end),
        2)                                  as net_interest_income_try,

        count(*)                            as txn_count

    from txns t
    join accounts a on t.account_id = a.account_id
    group by
        t.account_id,
        a.account_type,
        a.customer_id,
        a.branch_id,
        t.transaction_month
)

select * from monthly
