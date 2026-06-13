/*
  utils.sql
  ═════════
  Domain helper macros used across the project. Cross-database scalar/date
  helpers live in cross_db.sql.
*/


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
