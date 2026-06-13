/*
  financial_calculations.sql
  ══════════════════════════
  Reusable financial calculation macros for Acme Bank.
*/


-- ──────────────────────────────────────────────────────────────────────────
-- annualized_interest_income
-- Calculates interest income for a loan over a period.
--   principal * rate * days / 365
-- ──────────────────────────────────────────────────────────────────────────
{% macro annualized_interest_income(principal_col, rate_col, days_col) %}
    round(
        {{ principal_col }}
        * {{ rate_col }} / 100
        * {{ days_col }} / 365,
        2
    )
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- provision_amount
-- Calculates loan provision: outstanding * provision_rate / 100
-- ──────────────────────────────────────────────────────────────────────────
{% macro provision_amount(outstanding_col, rate_col) %}
    round(coalesce({{ outstanding_col }}, 0) * coalesce({{ rate_col }}, 0) / 100, 2)
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- npl_ratio
-- NPL ratio as a percentage: npl_exposure / total_exposure * 100
-- ──────────────────────────────────────────────────────────────────────────
{% macro npl_ratio(npl_col, total_col) %}
    case
        when coalesce({{ total_col }}, 0) > 0
        then round({{ npl_col }} / {{ total_col }} * 100, 4)
        else null
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- coverage_ratio
-- Provision coverage: provisions / npl_exposure * 100
-- ──────────────────────────────────────────────────────────────────────────
{% macro coverage_ratio(provision_col, npl_col) %}
    case
        when coalesce({{ npl_col }}, 0) > 0
        then round({{ provision_col }} / {{ npl_col }} * 100, 4)
        else null
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- loan_to_deposit_ratio (LDR / KMO)
-- Standard banking metric: gross_loans / total_deposits * 100
-- ──────────────────────────────────────────────────────────────────────────
{% macro loan_to_deposit_ratio(loans_col, deposits_col) %}
    case
        when coalesce({{ deposits_col }}, 0) > 0
        then round({{ loans_col }} / {{ deposits_col }} * 100, 4)
        else null
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- weighted_average_rate
-- Calculates value-weighted average interest rate.
-- Usage: {{ weighted_average_rate('interest_rate', 'outstanding_principal') }}
-- ──────────────────────────────────────────────────────────────────────────
{% macro weighted_average_rate(rate_col, weight_col) %}
    case
        when sum(coalesce({{ weight_col }}, 0)) > 0
        then round(
            sum(coalesce({{ rate_col }}, 0) * coalesce({{ weight_col }}, 0))
            / sum(coalesce({{ weight_col }}, 0)),
            4
        )
        else null
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- kkb_score_band: Standard KKB/Findeks score banding
-- ──────────────────────────────────────────────────────────────────────────
{% macro kkb_score_band(score_col) %}
    case
        when {{ score_col }} is null              then 'NO_SCORE'
        when {{ score_col }} < 500               then 'VERY_HIGH_RISK'
        when {{ score_col }} between 500 and 699 then 'HIGH_RISK'
        when {{ score_col }} between 700 and 899 then 'MEDIUM_RISK'
        when {{ score_col }} between 900 and 1099 then 'LOW_RISK'
        when {{ score_col }} between 1100 and 1299 then 'VERY_LOW_RISK'
        when {{ score_col }} >= 1300             then 'EXCELLENT'
        else 'UNKNOWN'
    end
{% endmacro %}
