/*
  rpt_liquidity_coverage_ratio
  ═════════════════════════════
  Simplified Liquidity Coverage Ratio (LCR / Likidite Karşılama Oranı).

  Per BDDK Likidite Karşılama Oranı Yönetmeliği (Basel III LCR):
    LCR = High Quality Liquid Assets (HQLA) / Net Cash Outflows (30-day) ≥ 100%

  HQLA components modelled here:
    Level 1: Cash + Central Bank reserves (100% weight)
    Level 2A: Government securities, TCMB bonds (85% weight)

  Net Cash Outflows (30-day stress scenario):
    - Retail deposit run-off: 5% of stable, 10% of less-stable
    - Wholesale deposit run-off: 25% of unsecured
    - Committed credit facilities: 10% of undrawn
    - Loan repayment inflows (offset): max 75% of outflows

  Note: This is a management-view approximation using available dbt data.
  The official BDDK LCR submission uses treasury system data with full
  Basel III haircut tables.

  Grain: one row per report_date (daily snapshot)
*/

with

-- ── Proxy for HQLA from demand deposit balances ───────────────────────────
-- In a real implementation this comes from the Treasury / ALM system.
-- We use TRY demand deposit balances as a proxy for Level 1 HQLA.
hqla_level1 as (
    select
        {{ today() }}                          as report_date,
        round(sum(
            case
                when a.account_type = 'DEMAND_DEPOSIT'
                     and a.currency  = 'TRY'
                     and a.is_active = 1
                then a.balance
                else 0
            end
        ), 2)                                   as hqla_level1_try,

        -- Level 2A proxy: FX demand deposits (haircut 15%)
        round(sum(
            case
                when a.account_type = 'DEMAND_DEPOSIT'
                     and a.currency != 'TRY'
                     and a.is_active = 1
                then a.balance * coalesce(f.try_rate, 0) * 0.85
                else 0
            end
        ), 2)                                   as hqla_level2a_try

    from {{ ref('stg_core_banking__accounts') }} a
    left join {{ ref('currency_codes') }} f on a.currency = f.currency_code
),

-- ── Net Cash Outflows (30-day stress) ─────────────────────────────────────
-- Retail deposit run-off
retail_outflows as (
    select
        {{ today() }}                          as report_date,

        -- Stable retail deposits (recognised customers, insured): 5% run-off
        round(sum(
            case
                when c.customer_type = 'RETAIL'
                     and a.account_type in ('DEMAND_DEPOSIT','SAVINGS')
                     and a.is_active = 1
                then a.balance * coalesce(f.try_rate, 1) * 0.05
                else 0
            end
        ), 2)                                   as stable_retail_runoff_try,

        -- Less-stable retail (uninsured, high-balance): 10% run-off
        round(sum(
            case
                when c.customer_type = 'RETAIL'
                     and a.account_type = 'TIME_DEPOSIT'
                     and a.is_active = 1
                then a.balance * coalesce(f.try_rate, 1) * 0.10
                else 0
            end
        ), 2)                                   as less_stable_retail_runoff_try,

        -- Wholesale (Corporate / SME unsecured): 25% run-off
        round(sum(
            case
                when c.customer_type in ('CORPORATE','SME')
                     and a.account_type in ('DEMAND_DEPOSIT','TIME_DEPOSIT')
                     and a.is_active = 1
                then a.balance * coalesce(f.try_rate, 1) * 0.25
                else 0
            end
        ), 2)                                   as wholesale_runoff_try

    from {{ ref('stg_core_banking__accounts') }} a
    join {{ ref('stg_core_banking__customers') }} c on a.customer_id = c.customer_id
    left join {{ ref('currency_codes') }} f on a.currency = f.currency_code
),

-- ── Loan repayment inflows (30-day) ───────────────────────────────────────
loan_inflows as (
    select
        {{ today() }}                          as report_date,
        round(sum(coalesce(p.scheduled_amount, 0)), 2) as expected_loan_inflows_try
    from {{ ref('stg_core_banking__loan_payments') }} p
    where p.payment_status = 'PENDING'
      and p.scheduled_payment_date
            between {{ today() }}
                and {{ add_days(today(), 30) }}
),

-- ── Assemble LCR ──────────────────────────────────────────────────────────
final as (
    select
        h.report_date,

        -- HQLA
        h.hqla_level1_try,
        h.hqla_level2a_try,
        h.hqla_level1_try + h.hqla_level2a_try  as total_hqla_try,

        -- Gross outflows
        r.stable_retail_runoff_try,
        r.less_stable_retail_runoff_try,
        r.wholesale_runoff_try,
        r.stable_retail_runoff_try
            + r.less_stable_retail_runoff_try
            + r.wholesale_runoff_try             as total_gross_outflows_try,

        -- Inflows (capped at 75% of gross outflows per Basel III)
        least(
            coalesce(i.expected_loan_inflows_try, 0),
            (r.stable_retail_runoff_try
             + r.less_stable_retail_runoff_try
             + r.wholesale_runoff_try) * 0.75
        )                                        as capped_inflows_try,

        -- Net outflows = gross outflows - capped inflows
        greatest(0,
            r.stable_retail_runoff_try
            + r.less_stable_retail_runoff_try
            + r.wholesale_runoff_try
            - least(
                coalesce(i.expected_loan_inflows_try, 0),
                (r.stable_retail_runoff_try
                 + r.less_stable_retail_runoff_try
                 + r.wholesale_runoff_try) * 0.75
            )
        )                                        as net_cash_outflows_try,

        -- LCR % = HQLA / Net Outflows × 100 (must be ≥ 100%)
        case
            when greatest(0,
                r.stable_retail_runoff_try
                + r.less_stable_retail_runoff_try
                + r.wholesale_runoff_try
                - least(
                    coalesce(i.expected_loan_inflows_try, 0),
                    (r.stable_retail_runoff_try
                     + r.less_stable_retail_runoff_try
                     + r.wholesale_runoff_try) * 0.75
                )
            ) > 0
            then round(
                (h.hqla_level1_try + h.hqla_level2a_try)
                / greatest(0,
                    r.stable_retail_runoff_try
                    + r.less_stable_retail_runoff_try
                    + r.wholesale_runoff_try
                    - least(
                        coalesce(i.expected_loan_inflows_try, 0),
                        (r.stable_retail_runoff_try
                         + r.less_stable_retail_runoff_try
                         + r.wholesale_runoff_try) * 0.75
                    )
                ) * 100,
                2
            )
            else null
        end                                      as lcr_pct,

        -- Pass/fail flag (BDDK minimum = 100%)
        case
            when (h.hqla_level1_try + h.hqla_level2a_try) >= greatest(0,
                r.stable_retail_runoff_try
                + r.less_stable_retail_runoff_try
                + r.wholesale_runoff_try
                - least(
                    coalesce(i.expected_loan_inflows_try, 0),
                    (r.stable_retail_runoff_try
                     + r.less_stable_retail_runoff_try
                     + r.wholesale_runoff_try) * 0.75
                )
            )
            then 'PASS' else 'FAIL'
        end                                      as lcr_status

    from hqla_level1  h
    join retail_outflows r on h.report_date = r.report_date
    left join loan_inflows i on h.report_date = i.report_date
)

select * from final
