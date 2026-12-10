-- =====================================================================================
-- 02_load_raw_data.sql   (Snowsight worksheet, role ACCOUNTADMIN)
-- Lands the 5 CSV files into COMPLIANCE_RAW.RAW exactly as they are ("bronze" layer).
--
-- PRINCIPLE: land first, clean later.
--   * every business column is VARCHAR  -> a bad value ("n/a" in a number column, a date in
--     the wrong format) can never make the load fail or get silently changed
--   * no trimming, no fixing         -> raw stays an untouched copy of the source,
--     so you can always re-run dbt from it and trace any number back to the file
--   * two audit columns added by us   -> _loaded_at (when) and _source_file (which file)
--
-- Run PART A, then upload the files (see the guide), then run PART B.
-- =====================================================================================

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPLIANCE_WH;
USE SCHEMA COMPLIANCE_RAW.RAW;

-- ------------------------------------------------------------------ PART A: objects ----
CREATE OR REPLACE FILE FORMAT csv_format
  TYPE                         = CSV
  FIELD_DELIMITER              = ','
  SKIP_HEADER                  = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'      -- needed: some notes/locations contain commas
  EMPTY_FIELD_AS_NULL          = TRUE     -- ,, -> NULL
  TRIM_SPACE                   = FALSE    -- keep messy whitespace; dbt will clean it
  ENCODING                     = 'UTF8';

-- Internal stage = a folder inside Snowflake where you drop files before loading them.
CREATE STAGE IF NOT EXISTS landing_stage
  FILE_FORMAT = csv_format
  COMMENT     = 'Landing zone for raw compliance CSV files';

CREATE OR REPLACE TABLE controls (
  control_id        VARCHAR, control_name   VARCHAR, framework      VARCHAR,
  owner_department  VARCHAR, risk_level     VARCHAR, test_frequency VARCHAR,
  is_active         VARCHAR,
  _loaded_at        TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
  _source_file      VARCHAR
);

CREATE OR REPLACE TABLE employees (
  employee_id VARCHAR, full_name VARCHAR, email VARCHAR, department VARCHAR,
  location VARCHAR, hire_date VARCHAR, employment_status VARCHAR, manager_id VARCHAR,
  updated_at VARCHAR,
  _loaded_at   TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
  _source_file VARCHAR
);

CREATE OR REPLACE TABLE control_tests (
  test_id VARCHAR, control_id VARCHAR, region VARCHAR, tested_by VARCHAR,
  test_date VARCHAR, test_result VARCHAR, sample_size VARCHAR, exceptions_found VARCHAR,
  notes VARCHAR,
  _loaded_at   TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
  _source_file VARCHAR
);

CREATE OR REPLACE TABLE issues (
  issue_id VARCHAR, test_id VARCHAR, severity VARCHAR, opened_date VARCHAR,
  due_date VARCHAR, closed_date VARCHAR, status VARCHAR, owner_employee_id VARCHAR,
  _loaded_at   TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
  _source_file VARCHAR
);

CREATE OR REPLACE TABLE training_completions (
  employee_id VARCHAR, course_name VARCHAR, assigned_date VARCHAR, due_date VARCHAR,
  completed_date VARCHAR, score VARCHAR,
  _loaded_at   TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
  _source_file VARCHAR
);

-- >>> NOW UPLOAD THE 5 CSV FILES to COMPLIANCE_RAW.RAW.LANDING_STAGE (Snowsight UI), then:
LIST @landing_stage;        -- should show all 5 files

-- ------------------------------------------------------------------ PART B: load -------
-- Each COPY reads $1,$2,... = the CSV columns by position, plus METADATA$FILENAME for lineage.
-- _loaded_at is filled by its DEFAULT. The path is a prefix match, so it also finds
-- controls.csv.gz if you uploaded with SnowSQL PUT (which gzips by default).
COPY INTO controls (control_id, control_name, framework, owner_department, risk_level, test_frequency, is_active, _source_file)
FROM (SELECT $1,$2,$3,$4,$5,$6,$7, METADATA$FILENAME FROM @landing_stage/controls.csv)
FILE_FORMAT = (FORMAT_NAME = 'COMPLIANCE_RAW.RAW.CSV_FORMAT');

COPY INTO employees (employee_id, full_name, email, department, location, hire_date, employment_status, manager_id, updated_at, _source_file)
FROM (SELECT $1,$2,$3,$4,$5,$6,$7,$8,$9, METADATA$FILENAME FROM @landing_stage/employees.csv)
FILE_FORMAT = (FORMAT_NAME = 'COMPLIANCE_RAW.RAW.CSV_FORMAT');

COPY INTO control_tests (test_id, control_id, region, tested_by, test_date, test_result, sample_size, exceptions_found, notes, _source_file)
FROM (SELECT $1,$2,$3,$4,$5,$6,$7,$8,$9, METADATA$FILENAME FROM @landing_stage/control_tests.csv)
FILE_FORMAT = (FORMAT_NAME = 'COMPLIANCE_RAW.RAW.CSV_FORMAT');

COPY INTO issues (issue_id, test_id, severity, opened_date, due_date, closed_date, status, owner_employee_id, _source_file)
FROM (SELECT $1,$2,$3,$4,$5,$6,$7,$8, METADATA$FILENAME FROM @landing_stage/issues.csv)
FILE_FORMAT = (FORMAT_NAME = 'COMPLIANCE_RAW.RAW.CSV_FORMAT');

COPY INTO training_completions (employee_id, course_name, assigned_date, due_date, completed_date, score, _source_file)
FROM (SELECT $1,$2,$3,$4,$5,$6, METADATA$FILENAME FROM @landing_stage/training_completions.csv)
FILE_FORMAT = (FORMAT_NAME = 'COMPLIANCE_RAW.RAW.CSV_FORMAT');

-- ------------------------------------------------------------------ PART C: verify -----
-- Expected: controls 40 | employees 162 | control_tests 1322 | issues 137 | training_completions 1216
SELECT 'controls' AS table_name, COUNT(*) AS row_count FROM controls
UNION ALL SELECT 'employees',            COUNT(*) FROM employees
UNION ALL SELECT 'control_tests',        COUNT(*) FROM control_tests
UNION ALL SELECT 'issues',               COUNT(*) FROM issues
UNION ALL SELECT 'training_completions', COUNT(*) FROM training_completions;

-- Eyeball the mess dbt is about to fix:
SELECT DISTINCT test_result FROM control_tests ORDER BY 1;       -- Pass / PASS / pass / Passed / P ...
SELECT test_date FROM control_tests SAMPLE (10 ROWS);            -- three different date formats

-- (Re-loading? Snowflake remembers loaded files for 64 days and skips them. To reload:
--  TRUNCATE the table first and add  FORCE = TRUE  to the COPY statement.)
