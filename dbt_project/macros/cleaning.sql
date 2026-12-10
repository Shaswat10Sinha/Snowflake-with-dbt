{#
  Reusable cleaning helpers. Write the logic ONCE, use it in every staging model -
  that is the main reason to use dbt macros instead of copy-pasting SQL.
#}

{# Trim, collapse repeated whitespace to one space, and turn '' into NULL #}
{% macro clean_text(column) -%}
nullif(trim(regexp_replace({{ column }}, '\\s+', ' ')), '')
{%- endmacro %}


{# Parse a date that may arrive in any of the three formats present in the raw files.
   Each try_to_date returns NULL (instead of erroring) when the format does not match. #}
{% macro parse_mixed_date(column) -%}
coalesce(
    try_to_date(trim({{ column }}), 'YYYY-MM-DD'),
    try_to_date(trim({{ column }}), 'MM/DD/YYYY'),
    try_to_date(trim({{ column }}), 'DD-MON-YYYY')
)
{%- endmacro %}


{# 'Y' / 'yes' / 'TRUE' / '1'  ->  true ;  'N' / 'no' / 'FALSE' / '0'  ->  false ; anything else NULL #}
{% macro to_boolean_flag(column) -%}
case
    when lower(trim({{ column }})) in ('y', 'yes', 'true', '1')  then true
    when lower(trim({{ column }})) in ('n', 'no',  'false', '0') then false
end
{%- endmacro %}


{# Look a messy value up in the value_mapping seed.
     - found                  -> the standard value
     - blank / NULL           -> NULL
     - present but not mapped -> 'UNMAPPED'   (an accepted_values test then fails loudly,
                                               so a NEW spelling in the source never slips through silently) #}
{% macro map_value(column, domain) -%}
coalesce(
    (
        select m.standard_value
        from {{ ref('value_mapping') }} as m
        where m.domain = '{{ domain }}'
          and m.raw_value = lower(trim({{ column }}))
    ),
    case when nullif(trim({{ column }}), '') is null then null else 'UNMAPPED' end
)
{%- endmacro %}


{# The business "as of" date (a project variable) as a SQL date literal #}
{% macro as_of_date() -%}
cast('{{ var("as_of_date") }}' as date)
{%- endmacro %}
