/*
  utils.sql
  ═════════
  General-purpose, cross-database utility macros.

  Dialect-specific scalar functions live in cross_db.sql; date helpers
  (month_start, quarter_start, days_between, add_days, years_since) live there
  too. This file holds the domain-flavoured helpers used across the project.
*/


-- ──────────────────────────────────────────────────────────────────────────
-- safe_divide: numerator / denominator, returning default when the
--              denominator is zero or null. Avoids divide-by-zero errors.
-- ──────────────────────────────────────────────────────────────────────────
{% macro safe_divide(numerator, denominator, default_value='null') %}
    case
        when coalesce({{ denominator }}, 0) = 0
        then {{ default_value }}
        else {{ numerator }} / {{ denominator }}
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- coalesce_zero: coalesce a numeric column to 0.
-- ──────────────────────────────────────────────────────────────────────────
{% macro coalesce_zero(col) %}
    coalesce({{ col }}, 0)
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- mask_tckn: mask the Turkish National ID (11 digits), keeping only the
--            last 2 digits. Returns null for anything that is not 11 chars.
-- ──────────────────────────────────────────────────────────────────────────
{% macro mask_tckn(col) %}
    case
        when {{ str_length('trim(' ~ col ~ ')') }} = 11
        then {{ dbt.concat(["'***'", str_substr('trim(' ~ col ~ ')', 10, 2)]) }}
        else null
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- try_convert: convert an FX amount to TRY using a rate column.
--              Returns the original amount when the currency is already TRY,
--              and null when the rate is missing/zero.
-- ──────────────────────────────────────────────────────────────────────────
{% macro try_convert(amount_col, currency_col, rate_col) %}
    case
        when upper({{ currency_col }}) = 'TRY' then {{ amount_col }}
        when coalesce({{ rate_col }}, 0) > 0   then {{ amount_col }} * {{ rate_col }}
        else null
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- dpd_bucket: standard Days-Past-Due bucketing for BDDK reporting.
--             Single source of truth for DPD bands across the project.
-- ──────────────────────────────────────────────────────────────────────────
{% macro dpd_bucket(dpd_col) %}
    case
        when {{ dpd_col }} = 0                  then '0 DPD'
        when {{ dpd_col }} between 1 and 30     then '1-30 DPD'
        when {{ dpd_col }} between 31 and 60    then '31-60 DPD'
        when {{ dpd_col }} between 61 and 90    then '61-90 DPD'
        when {{ dpd_col }} between 91 and 180   then '91-180 DPD'
        when {{ dpd_col }} between 181 and 360  then '181-360 DPD'
        when {{ dpd_col }} > 360                then '360+ DPD'
        else 'UNKNOWN'
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- bddk_group_desc: human-readable BDDK group description (Turkish).
-- ──────────────────────────────────────────────────────────────────────────
{% macro bddk_group_desc(group_col) %}
    case {{ group_col }}
        when 1 then 'Standart Nitelikli'
        when 2 then 'Yakın İzleme'
        when 3 then 'Tahsil İmkânı Sınırlı'
        when 4 then 'Tahsili Şüpheli'
        when 5 then 'Zarar Niteliğindeki'
        else 'Bilinmeyen'
    end
{% endmacro %}
