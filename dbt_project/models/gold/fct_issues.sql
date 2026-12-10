-- Fact: one row per issue (grain = issue_id) with lifecycle metrics.
with issues as (
    select * from {{ ref('stg_issues') }}
),

tests as (
    select test_id, control_id from {{ ref('fct_control_tests') }}
),

controls as (
    select control_id, risk_level from {{ ref('dim_control') }}
),

joined as (
    select
        i.issue_id,
        i.test_id,
        t.control_id,
        coalesce(i.severity, c.risk_level)          as severity,        -- missing severity -> inherit the control's risk
        i.opened_date,
        i.due_date,
        i.closed_date,
        i.status,
        i.owner_employee_id,
        i.has_invalid_close_date,
        i.is_closed_without_date
    from issues as i
    inner join tests    as t on t.test_id = i.test_id
    inner join controls as c on c.control_id = t.control_id
),

metrics as (
    select
        *,
        status = 'CLOSED'                                                     as is_closed,
        -- only trust a close date that is not before the open date
        case when closed_date >= opened_date then closed_date end            as valid_closed_date
    from joined
)

select
    issue_id,
    test_id,
    control_id,
    severity,
    opened_date,
    date_trunc('month', opened_date)                                          as opened_month,
    due_date,
    closed_date,
    status,
    is_closed,
    owner_employee_id,
    has_invalid_close_date,
    is_closed_without_date,

    datediff('day', opened_date, valid_closed_date)                           as days_to_close,
    coalesce(valid_closed_date > due_date, false)                             as closed_late,

    not is_closed and due_date < {{ as_of_date() }}                           as is_overdue,
    case when not is_closed and due_date < {{ as_of_date() }}
         then datediff('day', due_date, {{ as_of_date() }}) else 0 end        as days_overdue,
    case when not is_closed
         then datediff('day', opened_date, {{ as_of_date() }}) end            as age_days,
    case
        when is_closed                                                        then 'Closed'
        when datediff('day', opened_date, {{ as_of_date() }}) <= 30           then '0-30 days'
        when datediff('day', opened_date, {{ as_of_date() }}) <= 60           then '31-60 days'
        when datediff('day', opened_date, {{ as_of_date() }}) <= 90           then '61-90 days'
        else '90+ days'
    end                                                                       as aging_bucket
from metrics
