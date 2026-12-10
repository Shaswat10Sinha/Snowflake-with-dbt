-- Fact: one row per control test execution (grain = test_id).
-- Integrity rule: a test must belong to a control that exists in dim_control.
-- The inner join therefore drops the orphan tests (warned about in silver/schema.yml).
select
    t.test_id,
    t.control_id,
    t.test_date,
    date_trunc('month', t.test_date)                                    as test_month,
    t.region,
    t.tested_by,
    t.test_result,

    -- Business definitions live HERE, once, so every dashboard agrees:
    t.test_result in ('PASS', 'FAIL', 'PASS_WITH_EXCEPTIONS')           as is_executed,
    t.test_result = 'PASS'                                              as is_pass,
    t.test_result = 'FAIL'                                              as is_fail,
    t.test_result = 'PASS_WITH_EXCEPTIONS'                              as is_pass_with_exceptions,

    t.sample_size,
    t.exceptions_found,
    div0null(t.exceptions_found, t.sample_size)                         as exception_rate
from {{ ref('stg_control_tests') }} as t
inner join {{ ref('dim_control') }} as c
    on c.control_id = t.control_id
where t.test_date is not null
