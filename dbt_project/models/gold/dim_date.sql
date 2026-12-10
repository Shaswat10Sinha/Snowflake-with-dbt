-- A calendar table: one row per day. BI tools join facts to it so every dashboard
-- uses the SAME definition of month / quarter / weekend.
with spine as (

    {{ dbt_utils.date_spine(
        datepart   = "day",
        start_date = "cast('2025-01-01' as date)",
        end_date   = "cast('2027-01-01' as date)"
    ) }}

),

days as (
    select cast(date_day as date) as date_day from spine
)

select
    date_day,
    year(date_day)                          as year_number,
    quarter(date_day)                       as quarter_number,
    'Q' || quarter(date_day) || ' ' || year(date_day) as year_quarter,
    month(date_day)                         as month_number,
    monthname(date_day)                     as month_name,
    to_char(date_day, 'YYYY-MM')            as year_month,
    date_trunc('month', date_day)           as month_start_date,
    dayname(date_day)                       as day_name,
    dayofweekiso(date_day) in (6, 7)        as is_weekend
from days
