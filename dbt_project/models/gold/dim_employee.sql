-- Dimension: one row per employee, enriched with manager name and tenure.
with emp as (
    select * from {{ ref('stg_employees') }}
)

select
    e.employee_id,
    e.full_name,
    e.email,
    e.department,
    e.location,
    e.hire_date,
    e.employment_status,
    e.employment_status in ('ACTIVE', 'ON_LEAVE')                         as is_current_employee,
    e.manager_id,
    m.full_name                                                           as manager_name,
    round(datediff('day', e.hire_date, {{ as_of_date() }}) / 365.25, 1)   as tenure_years
from emp as e
left join emp as m
    on m.employee_id = e.manager_id
