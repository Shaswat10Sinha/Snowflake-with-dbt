with src as (

    select * from {{ source('compliance_raw', 'issues') }}

),

cleaned as (

    select
        upper(trim(src.issue_id))                                 as issue_id,
        upper(trim(src.test_id))                                  as test_id,
        {{ map_value('src.severity', 'level') }}                  as severity,
        {{ parse_mixed_date('src.opened_date') }}                 as opened_date,
        {{ parse_mixed_date('src.due_date') }}                    as due_date,
        {{ parse_mixed_date('src.closed_date') }}                 as closed_date,
        {{ map_value('src.status', 'issue_status') }}             as status,
        upper(nullif(trim(src.owner_employee_id), ''))            as owner_employee_id,
        src._loaded_at
    from src

),

flagged as (

    select
        *,
        -- data-quality flags: we do not delete suspicious rows, we LABEL them so the business can see them
        coalesce(closed_date < opened_date, false)                as has_invalid_close_date,
        coalesce(status = 'CLOSED' and closed_date is null, false) as is_closed_without_date
    from cleaned

)

select * from flagged
qualify row_number() over (partition by issue_id order by _loaded_at desc) = 1
