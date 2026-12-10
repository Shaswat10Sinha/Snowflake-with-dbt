with src as (

    select * from {{ source('compliance_raw', 'employees') }}

),

cleaned as (

    select
        upper(trim(src.employee_id))                              as employee_id,
        initcap({{ clean_text('src.full_name') }})                as full_name,
        lower(nullif(trim(src.email), ''))                        as email,
        {{ map_value('src.department', 'department') }}          as department,
        {{ clean_text('src.location') }}                          as location,
        {{ parse_mixed_date('src.hire_date') }}                   as hire_date,
        upper(replace(trim(src.employment_status), ' ', '_'))     as employment_status,
        upper(nullif(trim(src.manager_id), ''))                   as manager_id,
        try_to_timestamp(trim(src.updated_at))                    as updated_at,
        src._loaded_at
    from src

)

select * from cleaned
-- The HR extract contains exact duplicates AND newer versions of the same employee
-- (department move, termination ...). Keep the LATEST version of each employee.
qualify row_number() over (
    partition by employee_id
    order by updated_at desc nulls last, _loaded_at desc
) = 1
