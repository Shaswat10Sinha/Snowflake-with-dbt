-- REPORT MART. Grain: one row per control - a "scorecard / heatmap" source.
-- Trailing-12-month pass rate + current issue backlog + last test outcome.
with tests as (
    select * from {{ ref('fct_control_tests') }}
),

last_test as (
    select control_id, test_date as last_test_date, test_result as last_test_result
    from tests
    where is_executed
    qualify row_number() over (partition by control_id order by test_date desc, test_id desc) = 1
),

l12m as (
    select
        control_id,
        count_if(is_executed)  as tests_executed_l12m,
        count_if(is_pass)      as tests_passed_l12m
    from tests
    where test_date >  dateadd('month', -12, {{ as_of_date() }})
      and test_date <= {{ as_of_date() }}
    group by 1
),

issue_backlog as (
    select
        control_id,
        count_if(not is_closed)  as open_issues,
        count_if(is_overdue)     as overdue_issues
    from {{ ref('fct_issues') }}
    group by 1
)

select
    c.control_id,
    c.control_name,
    c.framework,
    c.owner_department,
    c.risk_level,
    c.risk_rank,
    c.test_frequency,
    c.is_active,
    lt.last_test_date,
    lt.last_test_result,
    coalesce(l.tests_executed_l12m, 0)                           as tests_executed_l12m,
    coalesce(l.tests_passed_l12m, 0)                             as tests_passed_l12m,
    div0null(l.tests_passed_l12m, l.tests_executed_l12m)         as pass_rate_l12m,
    coalesce(b.open_issues, 0)                                   as open_issues,
    coalesce(b.overdue_issues, 0)                                as overdue_issues
from {{ ref('dim_control') }} as c
left join last_test     as lt on lt.control_id = c.control_id
left join l12m          as l  on l.control_id  = c.control_id
left join issue_backlog as b  on b.control_id  = c.control_id
