{{ config(severity='warn') }}

-- SINGULAR TEST: any query that returns rows = test failure (here only a warning).
-- The raw data deliberately contains issues "closed" before they were opened.
-- Silver FLAGS them (has_invalid_close_date) and gold ignores their close date, so this is a
-- visibility check for the data owner, not a pipeline blocker.
select
    issue_id,
    opened_date,
    closed_date
from {{ ref('stg_issues') }}
where has_invalid_close_date
