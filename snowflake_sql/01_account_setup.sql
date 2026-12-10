-- =====================================================================================
-- 01_account_setup.sql   (run once, in a Snowsight SQL worksheet, as ACCOUNTADMIN)
--
-- Creates: 1 warehouse, 4 databases (RAW + DEV/QA/PROD), 2 roles and their grants.
--
-- WHY separate databases per environment?
--   dev / qa / prod run the SAME dbt code. Only the target database changes, so
--   promoting a change = running the same project against the next database.
--   RAW is shared: every environment reads the same landed source files.
-- =====================================================================================
USE ROLE ACCOUNTADMIN;

-- ---- compute ------------------------------------------------------------------------
-- X-Small + 60s auto-suspend = the cheapest possible setup. Protects your trial credits.
CREATE WAREHOUSE IF NOT EXISTS COMPLIANCE_WH
  WAREHOUSE_SIZE      = 'XSMALL'
  AUTO_SUSPEND        = 60
  AUTO_RESUME         = TRUE
  INITIALLY_SUSPENDED = TRUE
  COMMENT             = 'Lab warehouse for dbt + Tableau';

-- ---- storage ------------------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS COMPLIANCE_RAW;      -- bronze: files landed as-is
CREATE DATABASE IF NOT EXISTS COMPLIANCE_DEV;      -- dbt output: silver + gold (your sandbox)
CREATE DATABASE IF NOT EXISTS COMPLIANCE_QA;       -- dbt output: silver + gold (testing)
CREATE DATABASE IF NOT EXISTS COMPLIANCE_PROD;     -- dbt output: silver + gold (what dashboards read)
CREATE SCHEMA   IF NOT EXISTS COMPLIANCE_RAW.RAW;

-- ---- roles (least privilege: the tool that transforms is not the tool that reports) --
CREATE ROLE IF NOT EXISTS DBT_ROLE      COMMENT = 'Runs dbt: reads RAW, owns DEV/QA/PROD';
CREATE ROLE IF NOT EXISTS REPORTER_ROLE COMMENT = 'BI tools: read-only on dbt output';

-- Let your own admin login switch into these roles (handy for testing "what would dbt / Tableau see?").
GRANT ROLE DBT_ROLE      TO ROLE ACCOUNTADMIN;
GRANT ROLE REPORTER_ROLE TO ROLE ACCOUNTADMIN;

GRANT USAGE, OPERATE ON WAREHOUSE COMPLIANCE_WH TO ROLE DBT_ROLE;
GRANT USAGE           ON WAREHOUSE COMPLIANCE_WH TO ROLE REPORTER_ROLE;

-- DBT_ROLE: read the raw data (including tables created later) ...
GRANT USAGE  ON DATABASE COMPLIANCE_RAW                 TO ROLE DBT_ROLE;
GRANT USAGE  ON SCHEMA   COMPLIANCE_RAW.RAW             TO ROLE DBT_ROLE;
GRANT SELECT ON ALL    TABLES IN SCHEMA COMPLIANCE_RAW.RAW TO ROLE DBT_ROLE;
GRANT SELECT ON FUTURE TABLES IN SCHEMA COMPLIANCE_RAW.RAW TO ROLE DBT_ROLE;

-- ... and fully own the three environment databases (dbt creates schemas/tables/views there).
GRANT ALL PRIVILEGES ON DATABASE COMPLIANCE_DEV  TO ROLE DBT_ROLE;
GRANT ALL PRIVILEGES ON DATABASE COMPLIANCE_QA   TO ROLE DBT_ROLE;
GRANT ALL PRIVILEGES ON DATABASE COMPLIANCE_PROD TO ROLE DBT_ROLE;

-- REPORTER_ROLE: read-only on anything dbt creates in DEV and PROD, including FUTURE objects
-- (dbt re-creates tables on every run; future grants make the access survive that).
GRANT USAGE  ON DATABASE COMPLIANCE_DEV  TO ROLE REPORTER_ROLE;
GRANT USAGE  ON DATABASE COMPLIANCE_PROD TO ROLE REPORTER_ROLE;
GRANT USAGE  ON FUTURE SCHEMAS IN DATABASE COMPLIANCE_DEV  TO ROLE REPORTER_ROLE;
GRANT USAGE  ON FUTURE SCHEMAS IN DATABASE COMPLIANCE_PROD TO ROLE REPORTER_ROLE;
GRANT SELECT ON FUTURE TABLES  IN DATABASE COMPLIANCE_DEV  TO ROLE REPORTER_ROLE;
GRANT SELECT ON FUTURE TABLES  IN DATABASE COMPLIANCE_PROD TO ROLE REPORTER_ROLE;
GRANT SELECT ON FUTURE VIEWS   IN DATABASE COMPLIANCE_DEV  TO ROLE REPORTER_ROLE;
GRANT SELECT ON FUTURE VIEWS   IN DATABASE COMPLIANCE_PROD TO ROLE REPORTER_ROLE;

-- sanity check
SHOW DATABASES LIKE 'COMPLIANCE%';
SHOW GRANTS TO ROLE DBT_ROLE;
