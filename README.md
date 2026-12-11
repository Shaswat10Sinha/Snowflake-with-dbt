# Compliance Analytics: dbt + Snowflake

SQL-based dbt models in Snowflake that turn raw compliance data into curated gold-layer datasets for reporting. The whole project is built and run inside Snowsight using **dbt Projects on Snowflake**, with no local dbt install.

## What this project does

Five raw compliance tables are loaded into Snowflake as text, cleaned in a silver layer, and modelled into dimensions, facts and report tables in a gold layer. Cleaning rules, business logic and data tests all live in version-controlled SQL and YAML.

| Raw table | Rows |
|---|---|
| controls | 40 |
| employees | 162 |
| control_tests | 1,322 |
| issues | 137 |
| training_completions | 1,216 |

The raw data is synthetic and deliberately messy: mixed date formats, inconsistent department names, blank values and duplicate loads.

## Architecture

```
Bronze (RAW)            Silver (SILVER)             Gold (GOLD)
all-VARCHAR tables  ->  stg_* views             ->  dim_ / fct_ / rpt_ tables
loaded as received      typed, cleaned, deduped     built for reporting

                 REFERENCE: department_mapping seed
```

| Layer | Schema | Materialization | Purpose |
|---|---|---|---|
| Bronze | `RAW` | tables | Raw CSVs loaded exactly as received, with source filename captured |
| Silver | `SILVER` | views | Typed, cleaned, deduplicated staging models |
| Reference | `REFERENCE` | seed | Department standardisation lookup |
| Gold | `GOLD` | tables | Dimensions, facts and report tables for BI tools |

Silver models are views, so they always read the latest raw data. Gold models are tables, so they need a rebuild (`dbt build`) to pick up new raw rows.

## Bronze: loading the raw data

1. Created the database, schemas, a dbt role and an XSMALL warehouse with a 60-second auto-suspend.
2. Uploaded the CSV files to an internal stage and defined a file format.
3. Ran `COPY INTO` into five all-VARCHAR tables, capturing the source file with `METADATA$FILENAME` and a load timestamp.

Everything is loaded as text so no row is lost on the way in. Typing happens in silver.

## Silver: cleaning

One `stg_` view per source table:

`stg_controls`, `stg_employees`, `stg_control_tests`, `stg_issues`, `stg_training_completions`

| Problem in raw data | Fix in silver |
|---|---|
| Mixed date formats | `parse_mixed_date` macro (built on `try_to_date`) gives one DATE type |
| Inconsistent department names | `department_mapping` seed joined in `stg_employees`, with an `UNMAPPED` fallback |
| Blank test results | Labelled `UNKNOWN` |
| Status value `Overdue` | Mapped to `OPEN`; overdue is calculated in gold instead |
| Duplicate loads | Latest row kept per ID with `QUALIFY ROW_NUMBER() ... = 1` |
| Bad numbers and timestamps | `try_to_number` and `try_to_timestamp` return NULL instead of failing |

Bad rows are flagged, not deleted, so they stay visible and auditable.

## Gold: reporting models

| Type | Models |
|---|---|
| Dimensions | `dim_control`, `dim_employee`, `dim_date` |
| Facts | `fct_control_tests`, `fct_issues`, `fct_training` |
| Reports | `rpt_control_effectiveness_monthly`, `rpt_issue_register`, `rpt_training_compliance`, `rpt_control_health` |

`dim_date` is generated in SQL with `generator()`. Report tables store counts rather than pre-computed rates, so a BI tool can recompute rates correctly at any level of grouping.

### Business rules

- **Pass rate** = PASS / executed tests. `PASS_WITH_EXCEPTIONS` is not counted as a pass. `NOT_TESTED` and `UNKNOWN` are outside the denominator.
- **Overdue** = not closed and `due_date` before the as-of date.
- **Aging** = open issues grouped into aging buckets.
- **Severity** = a missing issue severity inherits the control's risk rating.
- **Current employee** = status `ACTIVE` or `ON_LEAVE`.
- **Training pass** = score of 80 or higher.

## Macros, seed and variables

| Item | What it does |
|---|---|
| `clean_text` | Trims and standardises text fields |
| `parse_mixed_date` | Parses every date format seen in the raw data |
| `generate_schema_name` | Overrides dbt's default so models land in `silver` and `gold` exactly as named |
| `as_of_date` | Reads the `as_of_date` project variable so overdue and aging results are repeatable |
| `seeds/department_mapping.csv` | 19 rows mapping raw department values to standard values |

## Testing

Generic tests are declared in YAML next to the models.

- **Silver:** 12 data tests across `stg_controls`, `stg_control_tests` and `stg_employees`, including `accepted_values` on the department field so a new unmapped spelling is caught.
- **Gold:** tests on `dim_control`, `dim_employee`, `fct_control_tests` and `fct_issues`.

`dbt build` runs the seed, then the models, with tests interleaved in dependency order.

## Project structure

```
compliance_analytics/
├── dbt_project.yml
├── macros/
│   ├── generate_schema_name.sql
│   ├── cleaning.sql              # clean_text, parse_mixed_date
│   └── as_of_date.sql
├── seeds/
│   └── department_mapping.csv
└── models/
    ├── sources.yml               # source: raw (5 tables)
    ├── silver/
    │   ├── stg_controls.sql
    │   ├── stg_employees.sql
    │   ├── stg_control_tests.sql
    │   ├── stg_issues.sql
    │   ├── stg_training_completions.sql
    │   └── schema.yml
    └── gold/
        ├── dim_control.sql
        ├── dim_date.sql
        ├── dim_employee.sql
        ├── fct_control_tests.sql
        ├── fct_issues.sql
        ├── fct_training.sql
        ├── rpt_control_effectiveness_monthly.sql
        ├── rpt_issue_register.sql
        ├── rpt_training_compliance.sql
        ├── rpt_control_health.sql
        └── schema.yml
```

Key configuration in `dbt_project.yml`:

```yaml
models:
  compliance_analytics:
    +materialized: view
    silver:
      +schema: silver
      +materialized: view
    gold:
      +schema: gold
      +materialized: table

seeds:
  compliance_analytics:
    +schema: reference

vars:
  as_of_date: "2026-11-01"
```

## How to run it

**Requirements:** a Snowflake account with Snowsight and dbt Projects on Snowflake (dbt 1.9 with the Snowflake adapter).

1. Load the five raw tables into a `RAW` schema as all-VARCHAR tables (see Bronze above).
2. In Snowsight, create a new dbt project from the workspace and add the files from this repository.
3. Point the profile at your database, warehouse and role.
4. Run `dbt build` to load the seed, build silver and gold, and run all tests.
5. To run one model with everything it depends on, use `dbt build --select +model_name`.

## Lessons learned

- `ref()` resolves by model name, which comes from the file name. A missing "s" in `fct_control_tests.sql` broke every model that referenced it.
- Folder-level config in `dbt_project.yml` is case-sensitive. A folder named `Silver` did not match the `silver` config.
- Views read fresh data automatically. Tables need a rebuild.
- Flag bad data instead of deleting it.

## Tech stack

Snowflake, dbt (SQL and Jinja macros), YAML tests, Snowsight

## Author

Shaswat Sinha
