/*
  fct_net_interest_margin
  ════════════════════════
  Monthly Net Interest Margin (NIM / Net Faiz Marjı) by branch and region.

  NIM = (Interest Income - Interest Expense) / Average Earning Assets × 100

  Earning assets proxy = total active loan outstanding (TRY) per month.

  This is a key profitability KPI watched by the CFO and BDDK.
  Typically reported monthly alongside the income statement.

  Grain: one row per (transaction_month, branch_id)
*/

with

interest as (
    select * from {{ ref('int_monthly_interest_income') }}
),

branches as (
    select branch_id, branch_name, region_code, region_name
    from {{ ref('stg_core_banking__branches') }}
),

-- Earning assets: average outstanding loan balance per branch per month
loan_assets as (
    select
        branch_id,
        {{ month_start(today()) }}                as transaction_month,  -- current snapshot
        sum(outstanding_principal_try)      as earning_assets_try
    from {{ ref('fct_loans') }}
    where status in ('ACTIVE', 'RESTRUCTURED')
    group by branch_id, {{ month_start(today()) }}
),

branch_monthly as (
    select
        i.transaction_month,
        i.branch_id,
        b.branch_name,
        b.region_code,
        b.region_name,

        round(sum(i.interest_income_try), 2)    as total_interest_income_try,
        round(sum(i.interest_expense_try), 2)   as total_interest_expense_try,
        round(sum(i.fee_income_try), 2)         as total_fee_income_try,

        -- Net interest income
        round(
            sum(i.interest_income_try)
            - sum(i.interest_expense_try),
            2
        )                                       as net_interest_income_try,

        -- Total net revenue
        round(
            sum(i.interest_income_try)
            - sum(i.interest_expense_try)
            + sum(i.fee_income_try),
            2
        )                                       as total_net_revenue_try

    from interest i
    left join branches b on i.branch_id = b.branch_id
    group by
        i.transaction_month,
        i.branch_id,
        b.branch_name,
        b.region_code,
        b.region_name
),

with_nim as (
    select
        bm.*,
        la.earning_assets_try,

        -- Annualised NIM %
        -- NIM = (annual net interest income / avg earning assets) × 100
        -- We annualise monthly: × 12
        case
            when coalesce(la.earning_assets_try, 0) > 0
            then round(
                bm.net_interest_income_try * 12
                / la.earning_assets_try * 100,
                4
            )
            else null
        end                                     as nim_annualised_pct,

        -- Cost of funds ratio
        case
            when coalesce(la.earning_assets_try, 0) > 0
            then round(
                bm.total_interest_expense_try * 12
                / la.earning_assets_try * 100,
                4
            )
            else null
        end                                     as cost_of_funds_pct,

        {{ today() }}                          as snapshot_date

    from branch_monthly bm
    left join loan_assets la
        on bm.branch_id = la.branch_id
       and bm.transaction_month = la.transaction_month
)

select * from with_nim
