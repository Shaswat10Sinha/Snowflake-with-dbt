with src as (

    select * from {{ source('compliance_raw', 'controls') }}

),

cleaned as (

    select
        upper(trim(src.control_id))                              as control_id,
        {{ clean_text('src.control_name') }}                     as control_name,
        {{ map_value('src.framework', 'framework') }}            as framework,
        {{ map_value('src.owner_department', 'department') }}   as owner_department,
        {{ map_value('src.risk_level', 'level') }}               as risk_level,
        {{ map_value('src.test_frequency', 'frequency') }}       as test_frequency,
        {{ to_boolean_flag('src.is_active') }}                   as is_active,
        src._loaded_at
    from src

)

select * from cleaned
-- guarantee ONE row per control, keeping the most recently loaded version
qualify row_number() over (partition by control_id order by _loaded_at desc) = 1
