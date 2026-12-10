{#
  By default dbt names schemas  <target_schema>_<custom_schema>  (e.g. SILVER_GOLD) so that several
  developers can share one database. Here every environment has its OWN database
  (COMPLIANCE_DEV / _QA / _PROD), so we want clean, identical schema names in each:

      COMPLIANCE_DEV.SILVER   COMPLIANCE_QA.SILVER   COMPLIANCE_PROD.SILVER

  => the SAME code produces the SAME structure everywhere; only the database changes.
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema | trim | upper }}
    {%- else -%}
        {{ custom_schema_name | trim | upper }}
    {%- endif -%}
{%- endmacro %}
