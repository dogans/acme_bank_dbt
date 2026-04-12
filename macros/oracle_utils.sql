/*
  oracle_utils.sql
  ════════════════
  Oracle-specific utility macros that paper over SQL dialect differences.
  Use these instead of non-Oracle functions for portability.
*/


-- ──────────────────────────────────────────────────────────────────────────
-- safe_divide: Divide numerator by denominator; return null if denominator is
--              zero or null. Avoids ORA-01476.
-- Usage: {{ safe_divide('sum_paid', 'sum_scheduled') }}
-- ──────────────────────────────────────────────────────────────────────────
{% macro safe_divide(numerator, denominator, default_value='null') %}
    case
        when nvl({{ denominator }}, 0) = 0
        then {{ default_value }}
        else {{ numerator }} / {{ denominator }}
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- date_diff_days: Number of days between two dates (Oracle syntax).
-- Usage: {{ date_diff_days('maturity_date', 'sysdate') }}
-- ──────────────────────────────────────────────────────────────────────────
{% macro date_diff_days(end_date, start_date) %}
    (trunc({{ end_date }}) - trunc({{ start_date }}))
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- months_diff: Fractional months between two dates.
-- Usage: {{ months_diff('sysdate', 'open_date') }}
-- ──────────────────────────────────────────────────────────────────────────
{% macro months_diff(end_date, start_date) %}
    months_between(trunc({{ end_date }}), trunc({{ start_date }}))
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- trunc_month: First day of the month for a given date.
-- Usage: {{ trunc_month('transaction_date') }}
-- ──────────────────────────────────────────────────────────────────────────
{% macro trunc_month(date_col) %}
    trunc({{ date_col }}, 'MM')
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- trunc_quarter: First day of the quarter.
-- ──────────────────────────────────────────────────────────────────────────
{% macro trunc_quarter(date_col) %}
    trunc({{ date_col }}, 'Q')
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- fiscal_year: Turkish banking fiscal year (Jan–Dec).
--              Returns 4-digit year as string.
-- ──────────────────────────────────────────────────────────────────────────
{% macro fiscal_year(date_col) %}
    to_char({{ date_col }}, 'YYYY')
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- is_business_day: Returns 1 if the date is Mon–Fri (simplified — does not
--                  account for Turkish public holidays).
-- ──────────────────────────────────────────────────────────────────────────
{% macro is_business_day(date_col) %}
    case
        when to_char({{ date_col }}, 'DY', 'NLS_DATE_LANGUAGE=AMERICAN')
             not in ('SAT', 'SUN')
        then 1
        else 0
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- coalesce_zero: NVL to 0 for numeric columns.
-- ──────────────────────────────────────────────────────────────────────────
{% macro coalesce_zero(col) %}
    nvl({{ col }}, 0)
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- mask_tckn: Mask Turkish National ID (11 digits) showing only last 2.
-- ──────────────────────────────────────────────────────────────────────────
{% macro mask_tckn(col) %}
    case
        when length(trim({{ col }})) = 11
        then '***' || substr(trim({{ col }}), 10, 2)
        else null
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- try_convert: Convert FX amount to TRY using a rate column.
--              Returns original amount if currency is already TRY.
-- ──────────────────────────────────────────────────────────────────────────
{% macro try_convert(amount_col, currency_col, rate_col) %}
    case
        when upper({{ currency_col }}) = 'TRY' then {{ amount_col }}
        when nvl({{ rate_col }}, 0) > 0
        then {{ amount_col }} * {{ rate_col }}
        else null
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- dpd_bucket: Standard DPD (Days Past Due) bucketing for BDDK reporting.
-- ──────────────────────────────────────────────────────────────────────────
{% macro dpd_bucket(dpd_col) %}
    case
        when {{ dpd_col }} = 0                      then '0 DPD'
        when {{ dpd_col }} between 1 and 30          then '1-30 DPD'
        when {{ dpd_col }} between 31 and 60         then '31-60 DPD'
        when {{ dpd_col }} between 61 and 90         then '61-90 DPD'
        when {{ dpd_col }} between 91 and 180        then '91-180 DPD'
        when {{ dpd_col }} between 181 and 360       then '181-360 DPD'
        when {{ dpd_col }} > 360                     then '360+ DPD'
        else 'UNKNOWN'
    end
{% endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- bddk_group_desc: Human-readable BDDK group description (Turkish).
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
