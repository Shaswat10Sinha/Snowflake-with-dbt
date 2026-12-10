-- =====================================================================================
-- 03_dbt_user_keypair.sql   (Snowsight worksheet, role ACCOUNTADMIN)
--
-- Creates the user that dbt logs in as, using KEY-PAIR authentication.
--
-- WHY key pair?  Snowflake retired single-factor (password-only) sign-in in 2026, so a plain
-- username/password profile no longer works for tools. Key pair = you keep a PRIVATE key
-- file on your machine, Snowflake stores only the matching PUBLIC key, and every connection
-- proves identity by signing a short-lived token with the private key. Nothing secret is
-- ever sent over the wire, and there is no password to rotate or leak.
--
-- First generate the keys on your computer (commands in the guide), then paste the PUBLIC key
-- (one line, no BEGIN/END lines) between the quotes below.
-- =====================================================================================
USE ROLE ACCOUNTADMIN;

-- TYPE = SERVICE : a non-human identity (no password, no MFA prompt) - exactly what a
-- pipeline like dbt or a Bitbucket CI job should use.
CREATE USER IF NOT EXISTS DBT_USER
  TYPE              = SERVICE
  DEFAULT_ROLE      = DBT_ROLE
  DEFAULT_WAREHOUSE = COMPLIANCE_WH
  COMMENT           = 'dbt service user (key-pair auth)';

GRANT ROLE DBT_ROLE TO USER DBT_USER;

ALTER USER DBT_USER SET RSA_PUBLIC_KEY = 'PASTE_YOUR_PUBLIC_KEY_HERE';

-- Verify: RSA_PUBLIC_KEY_FP should now show a fingerprint like SHA256:xxxx...
DESC USER DBT_USER;
