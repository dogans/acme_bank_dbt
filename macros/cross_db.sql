/*
  cross_db.sql
  ════════════
  Cross-database compatibility layer.

  These macros paper over SQL-dialect differences so that every model in this
  project runs unchanged on DuckDB, PostgreSQL, SQL Server (2022+), and Oracle.

  Design:
    - One macro per divergent scalar function, dispatched with adapter.dispatch.
    - The `default__` implementation targets DuckDB + PostgreSQL (the common case).
    - `sqlserver__` / `oracle__` overrides only where the dialect truly differs.
    - For date math we delegate to dbt's own cross-db macros
      ({{ dbt.date_trunc }}, {{ dbt.dateadd }}, {{ dbt.datediff }}, {{ dbt.concat }}),
      which every supported adapter already implements.

  Add the project name to the dispatch search path so overrides are found:
  see `dispatch` config in dbt_project.yml.
*/


-- ──────────────────────────────────────────────────────────────────────────
-- today: current date as a DATE (no time component).
-- ──────────────────────────────────────────────────────────────────────────
{% macro today() -%}
    {{ return(adapter.dispatch('today', 'acme_bank_dbt')()) }}
{%- endmacro %}

{% macro default__today() -%}
    current_date
{%- endmacro %}

{% macro sqlserver__today() -%}
    cast(getdate() as date)
{%- endmacro %}

{% macro oracle__today() -%}
    trunc(sysdate)
{%- endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- to_date_safe: strip any time component, returning a DATE.
-- Replaces Oracle's trunc(<col>) for date columns.
-- ──────────────────────────────────────────────────────────────────────────
{% macro to_date_safe(col) -%}
    cast({{ col }} as date)
{%- endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- proper_case: title-case a string (cosmetic — names only).
-- initcap exists on PostgreSQL/Oracle; DuckDB & SQL Server lack it, so we
-- fall back to a trimmed passthrough there.
-- ──────────────────────────────────────────────────────────────────────────
{% macro proper_case(col) -%}
    {{ return(adapter.dispatch('proper_case', 'acme_bank_dbt')(col)) }}
{%- endmacro %}

{% macro default__proper_case(col) -%}
    trim({{ col }})
{%- endmacro %}

{% macro postgres__proper_case(col) -%}
    initcap(trim({{ col }}))
{%- endmacro %}

{% macro oracle__proper_case(col) -%}
    initcap(trim({{ col }}))
{%- endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- year_of: 4-digit year of a date, as a string.
-- ──────────────────────────────────────────────────────────────────────────
{% macro year_of(col) -%}
    {{ return(adapter.dispatch('year_of', 'acme_bank_dbt')(col)) }}
{%- endmacro %}

{% macro default__year_of(col) -%}
    cast(extract(year from {{ col }}) as varchar)
{%- endmacro %}

{% macro sqlserver__year_of(col) -%}
    cast(year({{ col }}) as varchar(4))
{%- endmacro %}

{% macro oracle__year_of(col) -%}
    to_char({{ col }}, 'YYYY')
{%- endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- str_length: character length of a string.
-- ──────────────────────────────────────────────────────────────────────────
{% macro str_length(col) -%}
    {{ return(adapter.dispatch('str_length', 'acme_bank_dbt')(col)) }}
{%- endmacro %}

{% macro default__str_length(col) -%}
    length({{ col }})
{%- endmacro %}

{% macro sqlserver__str_length(col) -%}
    len({{ col }})
{%- endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- str_substr: substring(col, start, length). 1-based start (SQL standard).
-- ──────────────────────────────────────────────────────────────────────────
{% macro str_substr(col, start, length) -%}
    {{ return(adapter.dispatch('str_substr', 'acme_bank_dbt')(col, start, length)) }}
{%- endmacro %}

{% macro default__str_substr(col, start, length) -%}
    substr({{ col }}, {{ start }}, {{ length }})
{%- endmacro %}

{% macro sqlserver__str_substr(col, start, length) -%}
    substring({{ col }}, {{ start }}, {{ length }})
{%- endmacro %}


-- ──────────────────────────────────────────────────────────────────────────
-- Convenience date wrappers (delegate to dbt's cross-db macros) so model SQL
-- reads cleanly and stays dialect-free.
-- ──────────────────────────────────────────────────────────────────────────

-- First day of the month for a date.
{% macro month_start(col) -%}
    {{ dbt.date_trunc('month', col) }}
{%- endmacro %}

-- First day of the quarter for a date.
{% macro quarter_start(col) -%}
    {{ dbt.date_trunc('quarter', col) }}
{%- endmacro %}

-- Whole days between two dates: (end_date - start_date).
{% macro days_between(end_date, start_date) -%}
    {{ dbt.datediff(start_date, end_date, 'day') }}
{%- endmacro %}

-- Add (or subtract, with a negative n) days to a date.
{% macro add_days(date_expr, n) -%}
    {{ dbt.dateadd('day', n, date_expr) }}
{%- endmacro %}

-- Whole years between a date and today (used for age / tenure).
{% macro years_since(col) -%}
    cast(floor({{ dbt.datediff(col, today(), 'day') }} / 365.25) as integer)
{%- endmacro %}
