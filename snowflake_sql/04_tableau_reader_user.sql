-- =====================================================================================
-- 04_tableau_reader_user.sql   (Snowsight worksheet, role ACCOUNTADMIN)
-- A READ-ONLY user for Tableau. Run this just before the Tableau step.
--
-- WHY not let Tableau use DBT_USER?  Separation of duties: the BI tool should be able to
-- read finished gold tables and nothing else - it must never be able to modify or drop them.
-- (For the lab you may reuse the same public key; in a real company use a separate key pair.)
-- =====================================================================================
USE ROLE ACCOUNTADMIN;

CREATE USER IF NOT EXISTS TABLEAU_USER
  TYPE              = SERVICE
  DEFAULT_ROLE      = REPORTER_ROLE
  DEFAULT_WAREHOUSE = COMPLIANCE_WH
  COMMENT           = 'Read-only BI user (key-pair auth)';

GRANT ROLE REPORTER_ROLE TO USER TABLEAU_USER;

ALTER USER TABLEAU_USER SET RSA_PUBLIC_KEY = 'PASTE_YOUR_PUBLIC_KEY_HERE';

-- Check what the BI tool will see (run after dbt has built the tables):
USE ROLE REPORTER_ROLE;
SELECT * FROM COMPLIANCE_PROD.GOLD.RPT_CONTROL_HEALTH LIMIT 10;
