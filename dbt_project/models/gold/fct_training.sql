-- Fact: one row per employee + course + year (grain from stg_training_completions).
select
    tr.employee_id,
    tr.course_name,
    tr.training_year,
    tr.assigned_date,
    tr.due_date,
    tr.completed_date,
    tr.score,

    tr.completed_date is not null                                             as is_completed,
    coalesce(tr.completed_date <= tr.due_date, false)                         as completed_on_time,
    case when tr.completed_date > tr.due_date
         then datediff('day', tr.due_date, tr.completed_date) end             as days_late,
    coalesce(tr.score >= 80, false)                                           as passed_assessment,
    tr.completed_date is null and tr.due_date < {{ as_of_date() }}            as is_overdue
from {{ ref('stg_training_completions') }} as tr
inner join {{ ref('dim_employee') }} as e      -- drops the orphan employee id
    on e.employee_id = tr.employee_id
