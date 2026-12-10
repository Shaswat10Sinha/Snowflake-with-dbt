# dbt + Snowflake + Tableau lab: compliance reporting

Full step-by-step guide with the theory: https://claude.ai/artifact/NFGrkeykusMfBsiTPxkoWB

## Quick start (details and explanations are in the guide)

1. Snowflake trial -> run `snowflake_sql/01_account_setup.sql`
2. Run part A of `snowflake_sql/02_load_raw_data.sql`, upload `data/raw/*.csv` to `LANDING_STAGE`, run parts B and C
3. Generate an RSA key pair, run `snowflake_sql/03_dbt_user_keypair.sql` with your public key
4. In `dbt_project/`:
   ```
   python3 -m venv .venv && source .venv/bin/activate
   pip install -r requirements.txt
   export SNOWFLAKE_ACCOUNT=orgname-accountname SNOWFLAKE_USER=DBT_USER
   export SNOWFLAKE_PRIVATE_KEY_PATH=$HOME/.snowflake/keys/rsa_key.p8
   dbt deps && dbt debug
   dbt build                      # dev
   dbt build --target qa && dbt build --target prod
   ```
5. Run `snowflake_sql/04_tableau_reader_user.sql`, connect Tableau to `COMPLIANCE_PROD.GOLD`

## Layout

| Path | What |
| --- | --- |
| `data/raw/` | 5 deliberately messy CSVs |
| `scripts/generate_data.py` | Regenerates the CSVs and `seeds/value_mapping.csv` (seeded) |
| `snowflake_sql/` | Account setup, raw load, dbt user, Tableau user |
| `dbt_project/models/silver/` | Cleaned staging models (views) |
| `dbt_project/models/gold/` | Dimensions, facts, `rpt_*` marts for Tableau (tables) |
| `dbt_project/bitbucket-pipelines.yml` | PR -> dev, develop -> QA, main -> PROD (manual) |

Tested with dbt-core 1.12.7 and dbt-snowflake 1.12.5.
