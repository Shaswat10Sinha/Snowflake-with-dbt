-- Dimension: one row per control, with a few derived business attributes.
select
    control_id,
    control_name,
    framework,
    owner_department,
    risk_level,
    case risk_level
        when 'CRITICAL' then 4
        when 'HIGH'     then 3
        when 'MEDIUM'   then 2
        when 'LOW'      then 1
    end                                         as risk_rank,      -- numeric so BI tools can sort by risk
    test_frequency,
    case test_frequency
        when 'MONTHLY'   then 12
        when 'QUARTERLY' then 4
        when 'ANNUALLY'  then 1
    end                                         as expected_tests_per_year_per_region,
    is_active
from {{ ref('stg_controls') }}
