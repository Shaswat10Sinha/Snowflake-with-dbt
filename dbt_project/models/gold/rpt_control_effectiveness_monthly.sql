-- REPORT MART (what Tableau reads). Grain: month x framework x risk x owner dept x region.
-- Pre-aggregated + denormalised so the dashboard needs no joins.
-- Pass rate = PASS / executed tests. "Pass with exceptions" is NOT counted as a pass.
-- Store COUNTS (not just the rate) so the BI tool can re-aggregate correctly:
--     pass rate in Tableau = SUM([tests_passed]) / SUM([tests_executed])      (never AVG of pass_rate)
select
    f.test_month,
    d.year_month,
    d.year_quarter,
    c.framework,
    c.risk_level,
    c.owner_department,
    f.region,

    count(*)                                                      as tests_total,
    count_if(f.is_executed)                                       as tests_executed,
    count_if(f.is_pass)                                           as tests_passed,
    count_if(f.is_fail)                                           as tests_failed,
    count_if(f.is_pass_with_exceptions)                           as tests_passed_with_exceptions,
    count_if(not f.is_executed)                                   as tests_not_executed,
    coalesce(sum(f.exceptions_found), 0)                          as total_exceptions,
    div0null(count_if(f.is_pass), count_if(f.is_executed))        as pass_rate
from {{ ref('fct_control_tests') }}  as f
inner join {{ ref('dim_control') }}  as c on c.control_id = f.control_id
inner join {{ ref('dim_date') }}     as d on d.date_day   = f.test_month
group by 1, 2, 3, 4, 5, 6, 7
