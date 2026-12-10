-- REPORT MART. Grain: one row per issue, fully described (control, framework, owner, aging).
-- Use for: open issues by severity, overdue backlog, aging buckets, time-to-close.
select
    i.issue_id,
    i.control_id,
    c.control_name,
    c.framework,
    c.owner_department                  as control_owner_department,
    i.severity,
    i.status,
    i.is_closed,
    i.is_overdue,
    i.closed_late,
    i.aging_bucket,
    i.opened_date,
    i.opened_month,
    i.due_date,
    i.closed_date,
    i.days_to_close,
    i.days_overdue,
    i.age_days,
    e.full_name                         as issue_owner,
    e.department                        as issue_owner_department,
    i.has_invalid_close_date,
    i.is_closed_without_date,
    {{ as_of_date() }}                  as as_of_date
from {{ ref('fct_issues') }}      as i
inner join {{ ref('dim_control') }}  as c on c.control_id  = i.control_id
left  join {{ ref('dim_employee') }} as e on e.employee_id = i.owner_employee_id
