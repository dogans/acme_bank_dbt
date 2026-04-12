/*
  generate_schema_name
  ════════════════════
  Override dbt's default schema naming to produce consistent
  Oracle schema (user) names across environments.

  Convention:
    - prod:  use the schema configured in dbt_project.yml exactly
             (e.g. "staging" → STAGING, "marts" → MARTS)
    - dev:   prefix with developer's target schema
             (e.g. DEV_TURKISH_BANK_STAGING)
    - ci:    prefix with CI_ (e.g. CI_TURKISH_BANK_STAGING)

  Oracle schema names are always UPPERCASED.
*/

{% macro generate_schema_name(custom_schema_name, node) -%}

    {%- set default_schema = target.schema | upper -%}
    {%- set env = target.name | lower -%}

    {%- if custom_schema_name is none -%}

        {{ default_schema }}

    {%- elif env == 'prod' -%}

        {# In prod, use exact custom schema — no prefix #}
        {{ custom_schema_name | upper | trim }}

    {%- else -%}

        {# In dev/ci, prefix with target schema for isolation #}
        {{ default_schema }}_{{ custom_schema_name | upper | trim }}

    {%- endif -%}

{%- endmacro %}
