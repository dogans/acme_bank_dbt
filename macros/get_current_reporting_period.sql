/*
  get_current_reporting_period
  ════════════════════════════
  Returns the reporting period for regulatory reports.
  In prod: first day of the current month.
  In dev/ci: configurable via variable, defaults to prior month-end.

  Usage:
    where transaction_month = {{ get_current_reporting_period() }}
*/

{% macro get_current_reporting_period() %}
    {%- if var('reporting_period', none) is not none -%}
        to_date('{{ var("reporting_period") }}', 'YYYY-MM-DD')
    {%- else -%}
        trunc(sysdate, 'MM')
    {%- endif -%}
{% endmacro %}


/*
  get_prior_reporting_period
  ══════════════════════════
  Returns the first day of the prior month.
*/
{% macro get_prior_reporting_period() %}
    add_months(trunc(sysdate, 'MM'), -1)
{% endmacro %}
