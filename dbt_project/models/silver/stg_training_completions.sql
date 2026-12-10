with src as (

    select * from {{ source('compliance_raw', 'training_completions') }}

),

cleaned as (

    select
        upper(trim(src.employee_id))                              as employee_id,
        initcap({{ clean_text('src.course_name') }})              as course_name,
        {{ parse_mixed_date('src.assigned_date') }}               as assigned_date,
        {{ parse_mixed_date('src.due_date') }}                    as due_date,
        {{ parse_mixed_date('src.completed_date') }}              as completed_date,
        try_to_number(replace(trim(src.score), '%', ''))          as score,   -- '92%' and '92' -> 92
        src._loaded_at
    from src

),

with_year as (

    select *, year(assigned_date) as training_year
    from cleaned

)

select * from with_year
-- one assignment per employee + course + year
qualify row_number() over (
    partition by employee_id, course_name, training_year
    order by completed_date desc nulls last, _loaded_at desc
) = 1
