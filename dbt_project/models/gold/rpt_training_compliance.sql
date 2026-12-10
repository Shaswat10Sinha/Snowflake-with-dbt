-- REPORT MART. Grain: department x course x year.
-- Business rule: only CURRENT employees (active / on leave) are "eligible" - terminated people
-- would drag completion rates down for reasons the business does not care about.
select
    e.department,
    f.course_name,
    f.training_year,
    count(*)                                                    as employees_assigned,
    count_if(f.is_completed)                                    as employees_completed,
    count_if(f.completed_on_time)                               as completed_on_time,
    count_if(f.is_overdue)                                      as overdue,
    div0null(count_if(f.is_completed), count(*))                as completion_rate,
    div0null(count_if(f.completed_on_time), count(*))           as on_time_rate,
    avg(f.score)                                                as avg_score
from {{ ref('fct_training') }}  as f
inner join {{ ref('dim_employee') }} as e on e.employee_id = f.employee_id
where e.is_current_employee
group by 1, 2, 3
