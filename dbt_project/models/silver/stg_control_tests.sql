with src as (

    select * from {{ source('compliance_raw', 'control_tests') }}

),

cleaned as (

    select
        upper(trim(src.test_id))                                  as test_id,
        upper(trim(src.control_id))                               as control_id,
        {{ map_value('src.region', 'region') }}                   as region,
        upper(nullif(trim(src.tested_by), ''))                    as tested_by,
        {{ parse_mixed_date('src.test_date') }}                   as test_date,

        -- blank result = we genuinely do not know -> 'UNKNOWN' (not silently counted as pass or fail)
        coalesce({{ map_value('src.test_result', 'test_result') }}, 'UNKNOWN') as test_result,

        try_to_number(trim(src.sample_size))                      as sample_size,       -- 'n/a' -> NULL
        try_to_number(trim(src.exceptions_found))                 as exceptions_found,
        {{ clean_text('src.notes') }}                             as notes,
        src._loaded_at
    from src

)

select * from cleaned
qualify row_number() over (partition by test_id order by _loaded_at desc) = 1
