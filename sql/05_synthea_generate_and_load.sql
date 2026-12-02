-- CA-DHCS Homework — 05_synthea_generate_and_load.sql
-- Synthea: generate + load. Run AFTER `terraform apply` (which creates RAW schema/tables).
--
-- STEP 0 — Generate (on your laptop, NOT in Snowflake, NOT in the timed hour):
--   git clone https://github.com/synthetichealth/synthea.git
--   cd synthea
--   # JDK 17+ required: java -version
--   ./run_synthea -p 100 -s 12345 California --exporter.csv.export=true
--   ls output/csv/
--   # 100 patients, seed 12345, California. CSVs in output/csv/.
--
-- STEP 1 — Check payer names (do this before you filter to Medicaid):
--   After generation, look at payers.csv NAME column.
--   Filter the curated build to the Medicaid payer in sql/06.
--   If no payer is literally named Medicaid, use the government payer
--   with the largest Unique_Customers and note its name in the demo.
--
-- STEP 2 — Load to Snowflake (Snowsight, ACCOUNTADMIN):
--   Option A (easiest in the demo): Snowsight → Data → Databases →
--     "CADHCS-Homework" → RAW → Tables → ... → Load Data, upload each CSV.
--   Option B (SnowSQL / CLI):
--     PUT file:///path/to/output/csv/patients.csv @%SYNTHEA_PATIENTS;
--     -- repeat per file, then COPY below.
--   The COPY statements below assume the files are already in the
--   internal stage RAW.SYNTHEA_STAGE. Create the stage first.

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";
USE SCHEMA RAW;

CREATE STAGE IF NOT EXISTS SYNTHEA_STAGE
  COMMENT = 'Synthea CSV upload stage. Synthetic data only.';

-- Upload with SnowSQL (run from your laptop, after `snowsql -a <account> -u <user>`):
--   PUT file:///path/to/synthea/output/csv/patients.csv @ "CADHCS-Homework".RAW.SYNTHEA_STAGE AUTO_COMPRESS=FALSE;
--   PUT file:///path/to/synthea/output/csv/claims.csv @ "CADHCS-Homework".RAW.SYNTHEA_STAGE AUTO_COMPRESS=FALSE;
--   PUT file:///path/to/synthea/output/csv/claims_transactions.csv @ "CADHCS-Homework".RAW.SYNTHEA_STAGE AUTO_COMPRESS=FALSE;
--   PUT file:///path/to/synthea/output/csv/payer_transitions.csv @ "CADHCS-Homework".RAW.SYNTHEA_STAGE AUTO_COMPRESS=FALSE;
--   PUT file:///path/to/synthea/output/csv/payers.csv @ "CADHCS-Homework".RAW.SYNTHEA_STAGE AUTO_COMPRESS=FALSE;
--   PUT file:///path/to/synthea/output/csv/conditions.csv @ "CADHCS-Homework".RAW.SYNTHEA_STAGE AUTO_COMPRESS=FALSE;
--   PUT file:///path/to/synthea/output/csv/encounters.csv @ "CADHCS-Homework".RAW.SYNTHEA_STAGE AUTO_COMPRESS=FALSE;

-- COPY — column order matches terraform/synthea.tf staging tables.
-- Synthea CSV headers differ from the staging column names, so COPY
-- lists the target columns explicitly and skips the header row.
-- If a COPY fails on a column, check the Synthea CSV header for that
-- file first — Synthea versions add/remove columns between releases.

COPY INTO SYNTHEA_PATIENTS (ID, BIRTHDATE, SSN, FIRST, LAST, GENDER, RACE, ETHNICITY, CITY, STATE, COUNTY, FIPS, ZIP)
  FROM @SYNTHEA_STAGE/patients.csv
  FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
  ON_ERROR = 'SKIP_FILE';

COPY INTO SYNTHEA_CLAIMS (ID, PATIENT_ID, PROVIDER_ID, PAYER_ID, DIAGNOSIS1, DIAGNOSIS2, SERVICE_DATE, STATUS1, OUTSTANDING1, CLAIM_TYPE_ID1)
  FROM @SYNTHEA_STAGE/claims.csv
  FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
  ON_ERROR = 'SKIP_FILE';

COPY INTO SYNTHEA_CLAIM_TXNS (ID, CLAIM_ID, PATIENT_ID, TXN_TYPE, AMOUNT, PROCEDURE_CODE, DIAGNOSIS_REF1, UNITS)
  FROM @SYNTHEA_STAGE/claims_transactions.csv
  FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
  ON_ERROR = 'SKIP_FILE';

COPY INTO SYNTHEA_PAYER_TRANSITIONS (PATIENT_ID, MEMBER_ID, START_YEAR, END_YEAR, PAYER_ID, OWNERSHIP)
  FROM @SYNTHEA_STAGE/payer_transitions.csv
  FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
  ON_ERROR = 'SKIP_FILE';

COPY INTO SYNTHEA_PAYERS (ID, NAME, OWNERSHIP, UNIQUE_CUSTOMERS, MEMBER_MONTHS)
  FROM @SYNTHEA_STAGE/payers.csv
  FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
  ON_ERROR = 'SKIP_FILE';

COPY INTO SYNTHEA_CONDITIONS (PATIENT_ID, ENCOUNTER_ID, START_DATE, STOP_DATE, CODE_SYSTEM, CODE, DESCRIPTION)
  FROM @SYNTHEA_STAGE/conditions.csv
  FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
  ON_ERROR = 'SKIP_FILE';

COPY INTO SYNTHEA_ENCOUNTERS (ID, PATIENT_ID, START_TS, ENCOUNTER_CLASS, CODE, DESCRIPTION, TOTAL_CLAIM_COST, PAYER_COVERAGE, REASON_CODE, REASON_DESCRIPTION)
  FROM @SYNTHEA_STAGE/encounters.csv
  FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
  ON_ERROR = 'SKIP_FILE';

-- Verify counts — expect ~100 patients, and claims/conditions in the hundreds.
SELECT 'PATIENTS' AS T, COUNT(*) AS N FROM SYNTHEA_PATIENTS
UNION ALL SELECT 'CLAIMS', COUNT(*) FROM SYNTHEA_CLAIMS
UNION ALL SELECT 'CONDITIONS', COUNT(*) FROM SYNTHEA_CONDITIONS
UNION ALL SELECT 'PAYERS', COUNT(*) FROM SYNTHEA_PAYERS
UNION ALL SELECT 'PAYER_TRANSITIONS', COUNT(*) FROM SYNTHEA_PAYER_TRANSITIONS;

-- Check payer names before you filter to Medicaid in sql/06:
SELECT NAME, OWNERSHIP, UNIQUE_CUSTOMERS, MEMBER_MONTHS FROM SYNTHEA_PAYERS ORDER BY NAME;
SELECT DISTINCT COUNTY FROM SYNTHEA_PATIENTS ORDER BY COUNTY;
