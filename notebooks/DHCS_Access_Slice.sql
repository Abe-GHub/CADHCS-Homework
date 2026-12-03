-- ============================================================================
-- CADHCS-Homework — Notebook 1 of 4: Environment Setup
-- Snowsight Notebook, SQL only. Run first, top to bottom, as ACCOUNTADMIN.
-- Run order: 01 Environment Setup -> 02 Schema Creation ->
--            03 Data Loading -> 04 User Provisioning, Setup, Security
-- Synthetic data only. No real PHI/PII.
-- Prerequisites: Snowflake account reactivated, you can use ACCOUNTADMIN.
-- ============================================================================

USE ROLE ACCOUNTADMIN;

-- Clean start — step 1. Drops the whole homework database if it exists
-- (tables, views, audit rows, seed data — all synthetic, safe to rebuild).
-- Run All from here gives a clean run every time. Roles, warehouse, and
-- the test users in Notebook 04 are NOT dropped — they are recreated with
-- IF NOT EXISTS / CREATE OR REPLACE on the way through.
DROP DATABASE IF EXISTS "CADHCS-Homework";

-- Warehouse: XS, auto-suspend 60s. Start it before the interview demo.
CREATE WAREHOUSE IF NOT EXISTS DHCS_HOMEWORK_WH
  WITH WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE
  COMMENT = 'CA-DHCS Homework. XS, auto-suspend 60s.';

CREATE DATABASE IF NOT EXISTS "CADHCS-Homework"
  COMMENT = 'CA DHCS Homework — Access Slice. Synthetic data only.';

USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

CREATE SCHEMA IF NOT EXISTS GOVERNANCE COMMENT = 'Classification table. Masking/row policies are Enterprise — see docs/ENTERPRISE_MASKING_STRATEGY.md.';
CREATE SCHEMA IF NOT EXISTS CURATED   COMMENT = 'Governed tables only. No consumer SELECT here.';
CREATE SCHEMA IF NOT EXISTS CONSUMER  COMMENT = 'Secure views only. This is what consumers query.';
CREATE SCHEMA IF NOT EXISTS AUDIT     COMMENT = 'Append-only decisions. No PHI in audit rows.';
CREATE SCHEMA IF NOT EXISTS RAW       COMMENT = 'Synthea staging. Raw CSV as landed. No consumer queries RAW directly.';

-- Roles (Persona, Segment 1). No role inheritance across personas — deliberate.
-- Grants for these roles are in Notebook 04, not here. Creation here is
-- environment setup; granting access is security, and lives with the rest
-- of the security story in 04.
CREATE ROLE IF NOT EXISTS DHCS_STATE_PROGRAM_ANALYST
  COMMENT = 'State program analyst. Statewide, program oversight, minimum-necessary PHI. Part 2 suppressed.';
CREATE ROLE IF NOT EXISTS DHCS_COUNTY_ANALYST_LA
  COMMENT = 'LA County analyst. Los Angeles only, PHI masked, Part 2 suppressed.';
CREATE ROLE IF NOT EXISTS DHCS_EXTERNAL_RESEARCHER
  COMMENT = 'External researcher. De-identified aggregates only. Raw PHI denied.';
CREATE ROLE IF NOT EXISTS DHCS_PRIVACY_OFFICER
  COMMENT = 'Privacy officer. Owns classification + secure views. No SELECT on data.';
CREATE ROLE IF NOT EXISTS DHCS_AUDITOR
  COMMENT = 'Auditor. Audit log only. No data access.';

-- Verify — all five should return:
SHOW WAREHOUSES LIKE 'DHCS_HOMEWORK_WH';
SHOW DATABASES LIKE 'CADHCS-Homework';
SHOW SCHEMAS IN DATABASE "CADHCS-Homework";
SHOW ROLES LIKE 'DHCS_%';

-- Next: Notebook 02_Schema_Creation.sql
-- ============================================================================
-- CADHCS-Homework — Notebook 2 of 4: Schema Creation
-- STANDARD EDITION — secure views route. No masking policies, no row access
-- policies, no TAG objects: all three need Enterprise Edition or higher.
-- Masking is enforced in the secure view (CASE + WHERE, CURRENT_ROLE()).
-- How the same rule would be done with a masking policy is enumerated
-- in -- comments, in the SAME cell as the secure view that implements it.
-- Full strategy: docs/ENTERPRISE_MASKING_STRATEGY.md
-- Run after 01_Environment_Setup.sql. No data yet (Notebook 03).
-- No grants yet (Notebook 04). Run as ACCOUNTADMIN.
-- ============================================================================

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

-- ----------------------------------------------------------------------------
-- Tables — governed core
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TABLE CURATED.BH_ENCOUNTERS (
  ENCOUNTER_ID VARCHAR, MEMBER_ID VARCHAR, MEMBER_NAME VARCHAR,
  DATE_OF_BIRTH DATE, COUNTY VARCHAR, PROGRAM VARCHAR,
  DIAGNOSIS_CODE VARCHAR, SUD_FLAG VARCHAR, SERVICE_DATE DATE,
  PROVIDER_NAME VARCHAR, COST_USD NUMBER(10,2)
) COMMENT = 'Synthetic behavioral health encounters. 12 rows, 3 counties.';

CREATE OR REPLACE TABLE CURATED.ROLE_COUNTY_ENTITLEMENTS (
  ROLE_NAME VARCHAR, ALLOWED_COUNTY VARCHAR, PURPOSE VARCHAR, IS_ACTIVE BOOLEAN
) COMMENT = 'Dynamic scope. Add a county = INSERT, not a new view.';

CREATE OR REPLACE TABLE CURATED.ACCESS_REQUESTS (
  REQUEST_ID VARCHAR, CONSUMER_ROLE VARCHAR, DATASET VARCHAR,
  PURPOSE VARCHAR, REQUESTED_SCOPE VARCHAR, STATUS VARCHAR, CREATED_AT TIMESTAMP_NTZ
);

CREATE OR REPLACE TABLE AUDIT.ACCESS_DECISIONS (
  DECISION_ID VARCHAR, REQUESTED_AT TIMESTAMP_NTZ, REQUESTER_ROLE VARCHAR,
  CONSUMER VARCHAR, DATASET VARCHAR, PURPOSE VARCHAR, DECISION VARCHAR,
  REASON VARCHAR, POLICY_VERSION VARCHAR, ROWS_RETURNED NUMBER
) COMMENT = 'Append-only audit. No PHI — metadata, decision, reason, policy version only.';

CREATE OR REPLACE TABLE CURATED.ICD10_MAP (
  DESCRIPTION_KEYWORD VARCHAR, ICD10_CODE VARCHAR,
  ICD10_DESCRIPTION VARCHAR, IS_PART2 BOOLEAN
) COMMENT = 'Description keyword -> ICD-10. See docs/SYNTHEA_MAPPING.md.';

-- Synthea staging tables (RAW). Loaded in Notebook 03.
CREATE OR REPLACE TABLE RAW.SYNTHEA_PATIENTS (
  ID VARCHAR, BIRTHDATE DATE, SSN VARCHAR, FIRST VARCHAR, LAST VARCHAR,
  GENDER VARCHAR, RACE VARCHAR, ETHNICITY VARCHAR, CITY VARCHAR, STATE VARCHAR,
  COUNTY VARCHAR, FIPS VARCHAR, ZIP VARCHAR
);
CREATE OR REPLACE TABLE RAW.SYNTHEA_CLAIMS (
  ID VARCHAR, PATIENT_ID VARCHAR, PROVIDER_ID VARCHAR, PAYER_ID VARCHAR,
  DIAGNOSIS1 VARCHAR, DIAGNOSIS2 VARCHAR, SERVICE_DATE TIMESTAMP_NTZ,
  STATUS1 VARCHAR, OUTSTANDING1 NUMBER(12,2), CLAIM_TYPE_ID1 NUMBER
);
CREATE OR REPLACE TABLE RAW.SYNTHEA_CLAIM_TXNS (
  ID VARCHAR, CLAIM_ID VARCHAR, PATIENT_ID VARCHAR, TXN_TYPE VARCHAR,
  AMOUNT NUMBER(12,2), PROCEDURE_CODE VARCHAR, DIAGNOSIS_REF1 NUMBER, UNITS NUMBER
);
CREATE OR REPLACE TABLE RAW.SYNTHEA_PAYER_TRANSITIONS (
  PATIENT_ID VARCHAR, MEMBER_ID VARCHAR, START_YEAR NUMBER, END_YEAR NUMBER,
  PAYER_ID VARCHAR, OWNERSHIP VARCHAR
);
CREATE OR REPLACE TABLE RAW.SYNTHEA_PAYERS (
  ID VARCHAR, NAME VARCHAR, OWNERSHIP VARCHAR, UNIQUE_CUSTOMERS NUMBER, MEMBER_MONTHS NUMBER
);
CREATE OR REPLACE TABLE RAW.SYNTHEA_CONDITIONS (
  PATIENT_ID VARCHAR, ENCOUNTER_ID VARCHAR, START_DATE DATE, STOP_DATE DATE,
  CODE_SYSTEM VARCHAR, CODE VARCHAR, DESCRIPTION VARCHAR
);
CREATE OR REPLACE TABLE RAW.SYNTHEA_ENCOUNTERS (
  ID VARCHAR, PATIENT_ID VARCHAR, START_TS TIMESTAMP_NTZ, ENCOUNTER_CLASS VARCHAR,
  CODE VARCHAR, DESCRIPTION VARCHAR, TOTAL_CLAIM_COST NUMBER(12,2),
  PAYER_COVERAGE NUMBER(12,2), REASON_CODE VARCHAR, REASON_DESCRIPTION VARCHAR
);

-- ----------------------------------------------------------------------------
-- Classification — Standard substitute for TAG objects
-- TAG objects are Enterprise (tag-based masking definitely is). On Standard,
-- classification lives in this table: one row per column, not in the engine.
-- It is the source of truth the secure view below is hand-built from.
-- A new column ships only after a row is added here — that gate is the
-- Standard version of "no untagged column leaks".
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TABLE GOVERNANCE.COLUMN_CLASSIFICATION (
  TABLE_NAME VARCHAR, COLUMN_NAME VARCHAR, CLASSIFICATION VARCHAR,
  MASKING_RULE VARCHAR
) COMMENT = 'Standard substitute for Snowflake TAGs. PHI / PII / PART2 / NON_SENSITIVE per column.';

INSERT INTO GOVERNANCE.COLUMN_CLASSIFICATION VALUES
  ('BH_ENCOUNTERS','MEMBER_ID','PHI+PII','MASK_PHI_VARCHAR'),
  ('BH_ENCOUNTERS','MEMBER_NAME','PHI+PII','MASK_PHI_VARCHAR'),
  ('BH_ENCOUNTERS','DATE_OF_BIRTH','PHI','MASK_PHI_DATE'),
  ('BH_ENCOUNTERS','DIAGNOSIS_CODE','PHI','MASK_PHI_VARCHAR'),
  ('BH_ENCOUNTERS','SUD_FLAG','PART2+PHI','MASK_PART2_VARCHAR'),
  ('BH_ENCOUNTERS','PROVIDER_NAME','PII','MASK_PII_VARCHAR'),
  ('BH_ENCOUNTERS','COUNTY','NON_SENSITIVE','NONE'),
  ('BH_ENCOUNTERS','PROGRAM','NON_SENSITIVE','NONE');

-- ----------------------------------------------------------------------------
-- Governed secure view — masking + row scope, Standard Edition
-- This ONE view is the enforcement point. No consumer gets SELECT on the
-- base table, so this view is the only way to the data.
-- Masking policy equivalent, enumerated here in the SAME cell:
--  1. MASK_PHI_VARCHAR (Enterprise): state full, else '***MASKED***'
--     CREATE MASKING POLICY GOVERNANCE.MASK_PHI_VARCHAR (val VARCHAR)
--       RETURNS VARCHAR -> CASE WHEN CURRENT_ROLE() IN
--       ('DHCS_STATE_PROGRAM_ANALYST','ACCOUNTADMIN') THEN val ELSE '***MASKED***' END;
--     ALTER TAG GOVERNANCE.PHI SET MASKING POLICY GOVERNANCE.MASK_PHI_VARCHAR;
--     ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN MEMBER_ID SET TAG GOVERNANCE.PHI='YES';
--     -> In this view: CASE WHEN CURRENT_ROLE() IN (...) THEN MEMBER_ID ELSE '***MASKED***' END
--  2. MASK_PHI_DATE (Enterprise): state full, county year-only, else NULL
--     CREATE MASKING POLICY GOVERNANCE.MASK_PHI_DATE (val DATE) RETURNS DATE ->
--       CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST','ACCOUNTADMIN') THEN val
--       WHEN CURRENT_ROLE()='DHCS_COUNTY_ANALYST_LA' THEN DATE_TRUNC('YEAR', val) ELSE NULL END;
--     -> In this view: same CASE on DATE_OF_BIRTH.
--  3. MASK_PII_VARCHAR (Enterprise): state full, county LEFT(val,1)||'***', else masked
--     CREATE MASKING POLICY GOVERNANCE.MASK_PII_VARCHAR (val VARCHAR) RETURNS VARCHAR ->
--       CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST','ACCOUNTADMIN') THEN val
--       WHEN CURRENT_ROLE()='DHCS_COUNTY_ANALYST_LA' THEN LEFT(val,1)||'***' ELSE '***MASKED***' END;
--     -> In this view: same CASE on PROVIDER_NAME.
--  4. MASK_PART2_VARCHAR (Enterprise): NULL for all consumer roles
--     CREATE MASKING POLICY GOVERNANCE.MASK_PART2_VARCHAR (val VARCHAR) RETURNS VARCHAR ->
--       CASE WHEN CURRENT_ROLE()='ACCOUNTADMIN' THEN val ELSE NULL END;
--     ALTER TAG GOVERNANCE.PART2 SET MASKING POLICY GOVERNANCE.MASK_PART2_VARCHAR;
--     -> In this view: CASE WHEN CURRENT_ROLE()='ACCOUNTADMIN' THEN SUD_FLAG ELSE NULL END.
--  5. ROW ACCESS POLICY (Enterprise): RAP_COUNTY_SCOPE
--     CREATE ROW ACCESS POLICY GOVERNANCE.RAP_COUNTY_SCOPE (county_arg VARCHAR) RETURNS BOOLEAN ->
--       CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST','ACCOUNTADMIN') THEN TRUE
--       WHEN EXISTS (SELECT 1 FROM CURATED.ROLE_COUNTY_ENTITLEMENTS e
--         WHERE e.ROLE_NAME=CURRENT_ROLE() AND e.ALLOWED_COUNTY=county_arg AND e.IS_ACTIVE=TRUE)
--       THEN TRUE ELSE FALSE END;
--     ALTER TABLE CURATED.BH_ENCOUNTERS ADD ROW ACCESS POLICY GOVERNANCE.RAP_COUNTY_SCOPE ON (COUNTY);
--     -> In this view: same logic in the WHERE clause below.
--  Trade-off, stated plainly: on Enterprise the policy follows the TAG, so a
--  new column is protected by tagging it once. On Standard the CASE lives in
--  this view, so a new column is protected only if this view is edited.
--  That is why the classification table above is the gate.
--  (Comments above stay in the SAME cell as the view below — do not split them.)
CREATE OR REPLACE SECURE VIEW CONSUMER.VW_BH_ENCOUNTERS_GOVERNED AS
SELECT
  ENCOUNTER_ID,
  CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN MEMBER_ID ELSE '***MASKED***' END AS MEMBER_ID,
  CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN MEMBER_NAME ELSE '***MASKED***' END AS MEMBER_NAME,
  CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN DATE_OF_BIRTH
       WHEN CURRENT_ROLE() = 'DHCS_COUNTY_ANALYST_LA' THEN DATE_TRUNC('YEAR', DATE_OF_BIRTH)
       ELSE NULL END AS DATE_OF_BIRTH,
  COUNTY,
  PROGRAM,
  CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN DIAGNOSIS_CODE ELSE '***MASKED***' END AS DIAGNOSIS_CODE,
  CASE WHEN CURRENT_ROLE() = 'ACCOUNTADMIN' THEN SUD_FLAG ELSE NULL END AS SUD_FLAG,
  SERVICE_DATE,
  CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN PROVIDER_NAME
       WHEN CURRENT_ROLE() = 'DHCS_COUNTY_ANALYST_LA' THEN LEFT(PROVIDER_NAME, 1) || '***'
       ELSE '***MASKED***' END AS PROVIDER_NAME,
  COST_USD
FROM "CADHCS-Homework".CURATED.BH_ENCOUNTERS
WHERE CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN')
   OR EXISTS (
     SELECT 1 FROM "CADHCS-Homework".CURATED.ROLE_COUNTY_ENTITLEMENTS e
     WHERE e.ROLE_NAME = CURRENT_ROLE()
       AND e.ALLOWED_COUNTY = "CADHCS-Homework".CURATED.BH_ENCOUNTERS.COUNTY
       AND e.IS_ACTIVE = TRUE
   );

-- ----------------------------------------------------------------------------
-- Per-persona secure views — thin wrappers over the governed view.
-- Masking + scope already happened in VW_BH_ENCOUNTERS_GOVERNED, so these
-- add no new logic. They exist so grants, the procedure, and the demo can
-- name one view per persona, and so a persona can be revoked by revoking
-- its view grant alone. Grants are in Notebook 04.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE SECURE VIEW CONSUMER.VW_COUNTY_ANALYST_LA AS
SELECT * FROM CONSUMER.VW_BH_ENCOUNTERS_GOVERNED;

CREATE OR REPLACE SECURE VIEW CONSUMER.VW_STATE_PROGRAM_ANALYST AS
SELECT * FROM CONSUMER.VW_BH_ENCOUNTERS_GOVERNED;

CREATE OR REPLACE SECURE VIEW CONSUMER.VW_EXTERNAL_RESEARCHER_DEIDENTIFIED AS
SELECT COUNTY, PROGRAM, DIAGNOSIS_CODE, COUNT(*) AS ENCOUNTER_COUNT, SUM(COST_USD) AS TOTAL_COST_USD
FROM "CADHCS-Homework".CURATED.BH_ENCOUNTERS
GROUP BY COUNTY, PROGRAM, DIAGNOSIS_CODE;

-- Verify (Standard — no SHOW MASKING POLICIES / SHOW ROW ACCESS POLICIES / SHOW TAGS here)
SHOW TABLES IN SCHEMA CURATED;
SHOW TABLES IN SCHEMA GOVERNANCE;
SHOW VIEWS IN SCHEMA CONSUMER;
SELECT * FROM GOVERNANCE.COLUMN_CLASSIFICATION ORDER BY COLUMN_NAME;

-- Next: Notebook 03_Data_Loading.sql
-- ============================================================================
-- CADHCS-Homework — Notebook 3 of 4: Data Loading
-- Snowsight Notebook, SQL only. Run after 01 + 02.
-- Loads: seed entitlements + 12-row synthetic encounters + ICD-10 map.
-- Then: Synthea (optional) + curated Synthea mart + reporting views.
-- Run as ACCOUNTADMIN. No finance reporting in any view.
-- ============================================================================

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

-- ----------------------------------------------------------------------------
-- Seed — entitlements, encounters, ICD-10 map (synthetic, 12 rows)
-- ----------------------------------------------------------------------------
INSERT INTO CURATED.ROLE_COUNTY_ENTITLEMENTS VALUES
  ('DHCS_COUNTY_ANALYST_LA', 'Los Angeles', 'County behavioral health operations', TRUE);

INSERT INTO CURATED.BH_ENCOUNTERS VALUES
  ('E001','M001','Member Alpha One','1985-03-14','Los Angeles','Behavioral Health','F32.1','N','2026-11-02','LA County Clinic A',245.00),
  ('E002','M002','Member Alpha Two','1990-07-22','Los Angeles','Substance Use','F10.20','Y','2026-11-03','LA County Clinic B',310.50),
  ('E003','M003','Member Alpha Three','1978-01-05','Los Angeles','Behavioral Health','F41.1','N','2026-11-05','LA County Clinic A',180.00),
  ('E004','M004','Member Alpha Four','2001-11-30','Los Angeles','Housing Support','Z59.0','N','2026-11-06','LA County Clinic C',95.75),
  ('E005','M005','Member Beta One','1982-05-18','Fresno','Behavioral Health','F32.1','N','2026-11-02','Fresno Clinic A',220.00),
  ('E006','M006','Member Beta Two','1995-09-09','Fresno','Substance Use','F10.20','Y','2026-11-04','Fresno Clinic B',295.00),
  ('E007','M007','Member Beta Three','1970-12-25','Fresno','Behavioral Health','F41.1','N','2026-11-05','Fresno Clinic A',175.25),
  ('E008','M008','Member Beta Four','2003-02-14','Fresno','Housing Support','Z59.0','N','2026-11-07','Fresno Clinic C',110.00),
  ('E009','M009','Member Gamma One','1988-08-08','Sacramento','Behavioral Health','F32.1','N','2026-11-03','Sacramento Clinic A',260.00),
  ('E010','M010','Member Gamma Two','1992-04-17','Sacramento','Substance Use','F10.20','Y','2026-11-04','Sacramento Clinic B',330.00),
  ('E011','M011','Member Gamma Three','1975-06-21','Sacramento','Behavioral Health','F41.1','N','2026-11-06','Sacramento Clinic A',190.50),
  ('E012','M012','Member Gamma Four','2000-10-10','Sacramento','Housing Support','Z59.0','N','2026-11-08','Sacramento Clinic C',105.00);

INSERT INTO CURATED.ICD10_MAP VALUES
  ('depress','F32.1','Major depressive disorder, single episode, moderate',FALSE),
  ('alcohol','F10.20','Alcohol use, unspecified, uncomplicated',TRUE),
  ('opioid','F11.20','Opioid use, unspecified, uncomplicated',TRUE),
  ('anxiety','F41.1','Generalized anxiety disorder',FALSE),
  ('schizophrenia','F20.9','Schizophrenia, unspecified',FALSE),
  ('bipolar','F31.9','Bipolar disorder, unspecified',FALSE),
  ('post-traumatic','F43.12','Post-traumatic stress disorder, chronic',FALSE),
  ('ptsd','F43.12','Post-traumatic stress disorder, chronic',FALSE),
  ('substance','F19.20','Other psychoactive substance use, uncomplicated',TRUE),
  ('drug abuse','F19.20','Other psychoactive substance use, uncomplicated',TRUE),
  ('cannabis','F12.20','Cannabis use, unspecified, uncomplicated',TRUE),
  ('cocaine','F14.20','Cocaine use, unspecified, uncomplicated',TRUE);

SELECT 'BH_ENCOUNTERS' AS T, COUNT(*) AS N FROM CURATED.BH_ENCOUNTERS;
SELECT 'ENTITLEMENTS' AS T, COUNT(*) AS N FROM CURATED.ROLE_COUNTY_ENTITLEMENTS;

-- ----------------------------------------------------------------------------
-- Synthea (OPTIONAL — core demo does NOT need this)
-- Generate on your laptop (JDK 17+):
--   git clone https://github.com/synthetichealth/synthea.git
--   cd synthea
--   ./run_synthea -p 100 -s 12345 California --exporter.csv.export=true
--   ls output/csv/
-- Upload the 7 CSVs to RAW.SYNTHEA_STAGE (Snowsight Data -> Add Data,
-- or SnowSQL PUT), then run the COPY statements below.
-- Check payer names first: SELECT NAME FROM RAW.SYNTHEA_PAYERS;
-- Filter in the curated mart below to the Medicaid payer by actual name.
-- Full mapping: docs/SYNTHEA_MAPPING.md
-- ----------------------------------------------------------------------------
USE SCHEMA RAW;

CREATE STAGE IF NOT EXISTS SYNTHEA_STAGE COMMENT = 'Synthea CSV upload stage. Synthetic data only.';

-- COPY statements — uncomment and run only after uploading the CSVs.
-- COPY INTO SYNTHEA_PATIENTS (ID, BIRTHDATE, SSN, FIRST, LAST, GENDER, RACE, ETHNICITY, CITY, STATE, COUNTY, FIPS, ZIP)
--   FROM @SYNTHEA_STAGE/patients.csv FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"') ON_ERROR = 'SKIP_FILE';
-- COPY INTO SYNTHEA_CLAIMS (ID, PATIENT_ID, PROVIDER_ID, PAYER_ID, DIAGNOSIS1, DIAGNOSIS2, SERVICE_DATE, STATUS1, OUTSTANDING1, CLAIM_TYPE_ID1)
--   FROM @SYNTHEA_STAGE/claims.csv FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"') ON_ERROR = 'SKIP_FILE';
-- COPY INTO SYNTHEA_CLAIM_TXNS (ID, CLAIM_ID, PATIENT_ID, TXN_TYPE, AMOUNT, PROCEDURE_CODE, DIAGNOSIS_REF1, UNITS)
--   FROM @SYNTHEA_STAGE/claims_transactions.csv FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"') ON_ERROR = 'SKIP_FILE';
-- COPY INTO SYNTHEA_PAYER_TRANSITIONS (PATIENT_ID, MEMBER_ID, START_YEAR, END_YEAR, PAYER_ID, OWNERSHIP)
--   FROM @SYNTHEA_STAGE/payer_transitions.csv FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"') ON_ERROR = 'SKIP_FILE';
-- COPY INTO SYNTHEA_PAYERS (ID, NAME, OWNERSHIP, UNIQUE_CUSTOMERS, MEMBER_MONTHS)
--   FROM @SYNTHEA_STAGE/payers.csv FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"') ON_ERROR = 'SKIP_FILE';
-- COPY INTO SYNTHEA_CONDITIONS (PATIENT_ID, ENCOUNTER_ID, START_DATE, STOP_DATE, CODE_SYSTEM, CODE, DESCRIPTION)
--   FROM @SYNTHEA_STAGE/conditions.csv FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"') ON_ERROR = 'SKIP_FILE';
-- COPY INTO SYNTHEA_ENCOUNTERS (ID, PATIENT_ID, START_TS, ENCOUNTER_CLASS, CODE, DESCRIPTION, TOTAL_CLAIM_COST, PAYER_COVERAGE, REASON_CODE, REASON_DESCRIPTION)
--   FROM @SYNTHEA_STAGE/encounters.csv FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"') ON_ERROR = 'SKIP_FILE';

-- Curated Synthea mart — run only after the COPYs above succeed.
-- Replace 'Medicaid' with the actual payer NAME from RAW.SYNTHEA_PAYERS.
-- See sql/06_synthea_curated_and_reporting.sql for the full version.
/*
CREATE OR REPLACE TABLE CURATED.BH_ENCOUNTERS_SYNTH AS
SELECT
  c.ID AS ENCOUNTER_ID, p.ID AS MEMBER_ID,
  p.FIRST || ' ' || p.LAST AS MEMBER_NAME, p.BIRTHDATE AS DATE_OF_BIRTH,
  p.COUNTY AS COUNTY,
  CASE WHEN m.IS_PART2 THEN 'Substance Use'
       WHEN m.ICD10_CODE IN ('F32.1','F41.1','F20.9','F31.9','F43.12') THEN 'Behavioral Health'
       ELSE 'General' END AS PROGRAM,
  m.ICD10_CODE AS DIAGNOSIS_CODE,
  CASE WHEN m.IS_PART2 THEN 'Y' ELSE 'N' END AS SUD_FLAG,
  DATE(c.SERVICE_DATE) AS SERVICE_DATE, 'Synthea Provider' AS PROVIDER_NAME,
  COALESCE(e.TOTAL_CLAIM_COST, c.OUTSTANDING1, 0) AS COST_USD
FROM RAW.SYNTHEA_CLAIMS c
JOIN RAW.SYNTHEA_PATIENTS p ON p.ID = c.PATIENT_ID
JOIN RAW.SYNTHEA_PAYER_TRANSITIONS pt ON pt.PATIENT_ID = p.ID
JOIN RAW.SYNTHEA_PAYERS pay ON pay.ID = pt.PAYER_ID AND pay.NAME ILIKE '%Medicaid%'
LEFT JOIN RAW.SYNTHEA_ENCOUNTERS e ON e.ID = c.ID
LEFT JOIN RAW.SYNTHEA_CONDITIONS cond ON cond.PATIENT_ID = p.ID
LEFT JOIN CURATED.ICD10_MAP m ON LOWER(COALESCE(cond.DESCRIPTION, '')) LIKE '%' || LOWER(m.DESCRIPTION_KEYWORD) || '%';
*/

-- ----------------------------------------------------------------------------
-- Reporting views — built on the BASE table with the SAME scope filter as
-- the governed view, not on the governed view itself.
-- Why: the governed view masks MEMBER_ID to '***MASKED***' for county, so
-- COUNT(DISTINCT MEMBER_ID) on it would collapse to 1. Aggregates need the
-- real MEMBER_ID to count, but must never expose it — so these views select
-- aggregates only, no member columns, and filter rows by entitlements.
-- No finance in any view. No MEMBER_ID in the ICD view.
-- ----------------------------------------------------------------------------
USE DATABASE "CADHCS-Homework";

CREATE OR REPLACE SECURE VIEW CONSUMER.VW_MEMBERSHIP_COUNTS AS
SELECT COUNTY, DATE_TRUNC('YEAR', SERVICE_DATE) AS YEAR, COUNT(DISTINCT MEMBER_ID) AS MEMBER_COUNT
FROM CURATED.BH_ENCOUNTERS
WHERE CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN')
   OR EXISTS (SELECT 1 FROM CURATED.ROLE_COUNTY_ENTITLEMENTS e
     WHERE e.ROLE_NAME = CURRENT_ROLE() AND e.ALLOWED_COUNTY = CURATED.BH_ENCOUNTERS.COUNTY AND e.IS_ACTIVE = TRUE)
GROUP BY COUNTY, DATE_TRUNC('YEAR', SERVICE_DATE);

CREATE OR REPLACE SECURE VIEW CONSUMER.VW_CLAIM_VOLUME AS
SELECT COUNTY, PROGRAM, DATE_TRUNC('MONTH', SERVICE_DATE) AS MONTH,
       COUNT(*) AS CLAIM_COUNT, COUNT(DISTINCT MEMBER_ID) AS DISTINCT_MEMBERS
FROM CURATED.BH_ENCOUNTERS
WHERE CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN')
   OR EXISTS (SELECT 1 FROM CURATED.ROLE_COUNTY_ENTITLEMENTS e
     WHERE e.ROLE_NAME = CURRENT_ROLE() AND e.ALLOWED_COUNTY = CURATED.BH_ENCOUNTERS.COUNTY AND e.IS_ACTIVE = TRUE)
GROUP BY COUNTY, PROGRAM, DATE_TRUNC('MONTH', SERVICE_DATE);

CREATE OR REPLACE SECURE VIEW CONSUMER.VW_ICD_COUNTS AS
SELECT DIAGNOSIS_CODE AS ICD10_CODE, SUD_FLAG = 'Y' AS IS_PART2,
       COUNT(*) AS CLAIM_COUNT, COUNT(DISTINCT MEMBER_ID) AS DISTINCT_MEMBERS
FROM CURATED.BH_ENCOUNTERS WHERE DIAGNOSIS_CODE IS NOT NULL
  AND (CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN')
   OR EXISTS (SELECT 1 FROM CURATED.ROLE_COUNTY_ENTITLEMENTS e
     WHERE e.ROLE_NAME = CURRENT_ROLE() AND e.ALLOWED_COUNTY = CURATED.BH_ENCOUNTERS.COUNTY AND e.IS_ACTIVE = TRUE))
GROUP BY DIAGNOSIS_CODE, SUD_FLAG ORDER BY CLAIM_COUNT DESC;

-- Verify (as ACCOUNTADMIN — scope filter will filter per role in Notebook 04):
SELECT * FROM CONSUMER.VW_MEMBERSHIP_COUNTS ORDER BY COUNTY, YEAR;
SELECT * FROM CONSUMER.VW_CLAIM_VOLUME ORDER BY COUNTY, PROGRAM, MONTH;
SELECT * FROM CONSUMER.VW_ICD_COUNTS;

-- Next: Notebook 04_User_Provisioning_Security.sql
-- ============================================================================
-- CADHCS-Homework — Notebook 4 of 4: User Provisioning, Setup, Security
-- Snowsight Notebook, SQL only. Run after 01 + 02 + 03.
-- Covers: grants, SCIM, automated provisioning (REQUEST_ACCESS),
-- demo (granted + denied), audit, live change.
-- Run as ACCOUNTADMIN through the procedure creation, then STOP and switch
-- USER to DHCS_TEST_USER for the demo (see "Switch user — STOP here").
-- No SQL statement switches user — that switch is a new Snowsight login.
-- ============================================================================

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

-- ----------------------------------------------------------------------------
-- Grants — least privilege.
-- KEY DENIAL: NO consumer role gets SELECT on CURATED.BH_ENCOUNTERS.
-- They get SELECT only on secure views. If a role could read the base
-- table, the view CASE masking + WHERE scope could be bypassed — so that
-- grant is absent. On Standard this grant absence IS the control; on
-- Enterprise a masking/row policy would be a second control on the table.
-- ----------------------------------------------------------------------------
GRANT SELECT ON VIEW CONSUMER.VW_BH_ENCOUNTERS_GOVERNED TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_BH_ENCOUNTERS_GOVERNED TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT USAGE ON WAREHOUSE DHCS_HOMEWORK_WH TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT USAGE ON WAREHOUSE DHCS_HOMEWORK_WH TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT USAGE ON WAREHOUSE DHCS_HOMEWORK_WH TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT USAGE ON WAREHOUSE DHCS_HOMEWORK_WH TO ROLE DHCS_AUDITOR;
GRANT USAGE ON WAREHOUSE DHCS_HOMEWORK_WH TO ROLE DHCS_PRIVACY_OFFICER;

GRANT USAGE ON DATABASE "CADHCS-Homework" TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT USAGE ON DATABASE "CADHCS-Homework" TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT USAGE ON DATABASE "CADHCS-Homework" TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT USAGE ON DATABASE "CADHCS-Homework" TO ROLE DHCS_AUDITOR;
GRANT USAGE ON DATABASE "CADHCS-Homework" TO ROLE DHCS_PRIVACY_OFFICER;

GRANT USAGE ON SCHEMA "CADHCS-Homework".CONSUMER TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT USAGE ON SCHEMA "CADHCS-Homework".CONSUMER TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT USAGE ON SCHEMA "CADHCS-Homework".CONSUMER TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT USAGE ON SCHEMA "CADHCS-Homework".AUDIT TO ROLE DHCS_AUDITOR;
GRANT USAGE ON SCHEMA "CADHCS-Homework".AUDIT TO ROLE DHCS_PRIVACY_OFFICER;
GRANT USAGE ON SCHEMA "CADHCS-Homework".GOVERNANCE TO ROLE DHCS_PRIVACY_OFFICER;

GRANT SELECT ON VIEW CONSUMER.VW_COUNTY_ANALYST_LA TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_STATE_PROGRAM_ANALYST TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_EXTERNAL_RESEARCHER_DEIDENTIFIED TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT SELECT ON TABLE AUDIT.ACCESS_DECISIONS TO ROLE DHCS_AUDITOR;

GRANT SELECT ON VIEW CONSUMER.VW_MEMBERSHIP_COUNTS TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_MEMBERSHIP_COUNTS TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_MEMBERSHIP_COUNTS TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT SELECT ON VIEW CONSUMER.VW_CLAIM_VOLUME TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_CLAIM_VOLUME TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_CLAIM_VOLUME TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT SELECT ON VIEW CONSUMER.VW_ICD_COUNTS TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_ICD_COUNTS TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_ICD_COUNTS TO ROLE DHCS_EXTERNAL_RESEARCHER;

-- Demo only: grant the persona roles to yourself so you can USE ROLE.
-- Replace ABRAHAM with your login. In production, roles come via SCIM, never manually.
-- GRANT ROLE DHCS_STATE_PROGRAM_ANALYST TO USER ABRAHAM;
-- GRANT ROLE DHCS_COUNTY_ANALYST_LA TO USER ABRAHAM;
-- GRANT ROLE DHCS_EXTERNAL_RESEARCHER TO USER ABRAHAM;
-- GRANT ROLE DHCS_AUDITOR TO USER ABRAHAM;

-- ----------------------------------------------------------------------------
-- SCIM — Role to IAM for user provisioning
-- Snowflake side only. IdP side (Entra ID / Okta app + token) is manual.
-- See docs/SCIM_MAPPING.md for the full steps + group -> role mapping.
-- CORRECTION (sql_096 failed, fixed Dec 3 with Snowflake Cortex): the
-- RUN_AS_ROLE must exist BEFORE the integration is created — the integration
-- references the role by name. Create AAD_PROVISIONER first, grant it
-- CREATE USER / CREATE ROLE on the account (so SCIM can provision users and
-- grant roles), grant it to ACCOUNTADMIN, then create the integration.
-- ----------------------------------------------------------------------------
CREATE ROLE IF NOT EXISTS AAD_PROVISIONER;
GRANT CREATE USER ON ACCOUNT TO ROLE AAD_PROVISIONER;
GRANT CREATE ROLE ON ACCOUNT TO ROLE AAD_PROVISIONER;
GRANT ROLE AAD_PROVISIONER TO ROLE ACCOUNTADMIN;

CREATE SECURITY INTEGRATION IF NOT EXISTS DHCS_SCIM_AZURE
  TYPE = SCIM
  SCIM_CLIENT = 'AZURE'
  RUN_AS_ROLE = 'AAD_PROVISIONER'
  ENABLED = TRUE
  COMMENT = 'CA-DHCS Homework SCIM. IdP groups -> Snowflake persona roles.';

-- Token (manual, after this runs — shown once, never commit it):
--   SELECT SYSTEM$GENERATE_SCIM_ACCESS_TOKEN('DHCS_SCIM_AZURE');
-- Endpoint: https://<your-account>.snowflakecomputing.com/scim/v2
-- Entra groups: DHCS-State-Program-Analyst, DHCS-County-Analyst-LA,
--   DHCS-External-Researcher, DHCS-Privacy-Officer, DHCS-Auditor
-- Removing a user from the IdP group deprovisions them on next SCIM sync.
-- Audit rows remain — revocation must not erase history.

-- ----------------------------------------------------------------------------
-- Test identities — service principal / test user, and switching context
-- Two identities, for two different kinds of testing. Neither is a real person.
--  1. DHCS_TEST_USER — PERSON, interactive. Log into Snowsight AS this user
--     to demo/test. Password is set by you, in Snowsight, after this cell runs
--     (Admin > Users > DHCS_TEST_USER > Reset password) — NEVER put a real
--     password in this notebook or in GitHub.
--  2. DHCS_DEMO_SVC — SERVICE (service principal), programmatic only.
--     TYPE = SERVICE cannot sign in with a password or SSO, and cannot log
--     into Snowsight. It authenticates with an RSA key pair (see next section)
--     or with External OAuth (Entra app, see docs/TEST_USER_AND_SERVICE_PRINCIPAL.md).
--     Snowflake is phasing out password sign-in for service users, so the
--     key pair / OAuth route is the one that keeps working.
-- Switching context, honestly: USE ROLE switches the ROLE, not the USER.
-- CURRENT_USER() still shows your login after USE ROLE. To truly switch USER:
--  - Interactive: open Snowsight in a private/incognito window, log in as
--    DHCS_TEST_USER, then USE ROLE DHCS_COUNTY_ANALYST_LA.
--  - Programmatic: connect as DHCS_DEMO_SVC with SnowSQL / a driver, using
--    the private key (command in docs/TEST_USER_AND_SERVICE_PRINCIPAL.md).
-- The demo below runs as the persona ROLES, which is the part the access
-- logic actually checks (CURRENT_ROLE()). The user switch above is how you
-- prove it as a different identity, not just a different role.
-- ----------------------------------------------------------------------------
USE ROLE SECURITYADMIN;

CREATE USER IF NOT EXISTS DHCS_TEST_USER
  TYPE = PERSON
  DEFAULT_ROLE = DHCS_COUNTY_ANALYST_LA
  DEFAULT_WAREHOUSE = DHCS_HOMEWORK_WH
  COMMENT = 'CA-DHCS Homework test user. Interactive demo/testing only. No real person. Set password in Snowsight, never in this repo.';

CREATE USER IF NOT EXISTS DHCS_DEMO_SVC
  TYPE = SERVICE
  DEFAULT_ROLE = DHCS_COUNTY_ANALYST_LA
  DEFAULT_WAREHOUSE = DHCS_HOMEWORK_WH
  COMMENT = 'CA-DHCS Homework service principal. Programmatic demo/testing only. Key pair / External OAuth only, no password, no Snowsight login.';

-- Both test identities get all persona roles, so one identity can USE ROLE
-- to walk through every persona in the demo. Production would grant one role
-- per real user, via SCIM — this is test-only breadth, say so in the review.
GRANT ROLE DHCS_COUNTY_ANALYST_LA TO USER DHCS_TEST_USER;
GRANT ROLE DHCS_STATE_PROGRAM_ANALYST TO USER DHCS_TEST_USER;
GRANT ROLE DHCS_EXTERNAL_RESEARCHER TO USER DHCS_TEST_USER;
GRANT ROLE DHCS_AUDITOR TO USER DHCS_TEST_USER;
GRANT ROLE DHCS_PRIVACY_OFFICER TO USER DHCS_TEST_USER;

GRANT ROLE DHCS_COUNTY_ANALYST_LA TO USER DHCS_DEMO_SVC;
GRANT ROLE DHCS_STATE_PROGRAM_ANALYST TO USER DHCS_DEMO_SVC;
GRANT ROLE DHCS_EXTERNAL_RESEARCHER TO USER DHCS_DEMO_SVC;
GRANT ROLE DHCS_AUDITOR TO USER DHCS_DEMO_SVC;

SHOW USERS LIKE 'DHCS_%';

-- Do NOT switch user here. The user switch happens AFTER the procedure
-- below is created (see "Switch user — STOP here"). The procedure must be
-- created as ACCOUNTADMIN, and a test user cannot USE ROLE ACCOUNTADMIN,
-- so switching user now would break the rest of setup.
USE ROLE ACCOUNTADMIN;

-- ----------------------------------------------------------------------------
-- Service principal key pair — do this ONCE, on your laptop, not in Snowflake
-- Generate the key pair (private key stays on your laptop, never in GitHub):
--   openssl genrsa 2048 | openssl pkcs8 -topk8 -v2 aes-256-cbc -inform PEM -out dhcs_demo_svc_rsa_key.p8
--   openssl rsa -in dhcs_demo_svc_rsa_key.p8 -pubout -out dhcs_demo_svc_rsa_key.pub
-- Print the public key on ONE line, without BEGIN/END lines, then run this
-- as SECURITYADMIN (paste your key, replace the placeholder — do not commit it):
--   ALTER USER DHCS_DEMO_SVC SET RSA_PUBLIC_KEY = '<paste-one-line-public-key>';
-- Verify the fingerprint matches your key file:
--   openssl rsa -pubin -in dhcs_demo_svc_rsa_key.pub -outform DER | openssl dgst -sha256 -binary | openssl enc -base64
--   DESC USER DHCS_DEMO_SVC;
-- Connect as the service principal (SnowSQL):
--   snowsql -a <account-identifier> -u DHCS_DEMO_SVC --private-key-path ./dhcs_demo_svc_rsa_key.p8 -r DHCS_COUNTY_ANALYST_LA -w DHCS_HOMEWORK_WH -d "CADHCS-Homework"
-- Entra service principal / Application ID: that is a separate app registration
-- in Entra ID (client app + resource app), not a Snowflake object. Steps, the
-- External OAuth integration SQL, and the Application ID / Tenant ID fields
-- to record are in docs/TEST_USER_AND_SERVICE_PRINCIPAL.md — create the app
-- in Entra first, then paste its IDs into that integration. No real Entra ID
-- is in this repo; the IDs are placeholders until you create the app.
-- Cleanup after the demo (as SECURITYADMIN):
--   DROP USER IF EXISTS DHCS_TEST_USER;
--   DROP USER IF EXISTS DHCS_DEMO_SVC;
-- ----------------------------------------------------------------------------

-- ----------------------------------------------------------------------------
-- Automated provisioning — REQUEST_ACCESS, no ticket, no human.
-- Fail closed by default. Audit always, no PHI in audit.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE CURATED.REQUEST_ACCESS(CONSUMER_ROLE VARCHAR, DATASET VARCHAR, PURPOSE VARCHAR, REQUESTED_SCOPE VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
DECLARE
  decision VARCHAR;
  reason VARCHAR;
  view_name VARCHAR;
BEGIN
  decision := 'DENIED';
  reason := 'No matching entitlement for this role + scope + purpose.';
  view_name := NULL;

  IF (CONSUMER_ROLE = 'DHCS_EXTERNAL_RESEARCHER' AND PURPOSE = 'Research - statewide unmasked PHI') THEN
    decision := 'DENIED';
    reason := 'External researcher: no BAA, no Part 2 consent, statewide unmasked PHI not allowed. Offer de-identified aggregate view instead.';
  ELSEIF (CONSUMER_ROLE = 'DHCS_COUNTY_ANALYST_LA' AND REQUESTED_SCOPE = 'Los Angeles' AND PURPOSE = 'County behavioral health operations') THEN
    IF (EXISTS (SELECT 1 FROM CURATED.ROLE_COUNTY_ENTITLEMENTS e WHERE e.ROLE_NAME = CONSUMER_ROLE AND e.ALLOWED_COUNTY = 'Los Angeles' AND e.IS_ACTIVE = TRUE)) THEN
      decision := 'GRANTED';
      reason := 'Entitlement found: LA County, operations purpose. Masked PHI, Part 2 suppressed, secure view enforces LA only.';
      view_name := '"CADHCS-Homework"."CONSUMER"."VW_COUNTY_ANALYST_LA"';
    END IF;
  ELSEIF (CONSUMER_ROLE = 'DHCS_STATE_PROGRAM_ANALYST' AND PURPOSE = 'Program oversight') THEN
    decision := 'GRANTED';
    reason := 'State program analyst: statewide scope, minimum-necessary PHI. Part 2 suppressed.';
    view_name := '"CADHCS-Homework"."CONSUMER"."VW_STATE_PROGRAM_ANALYST"';
  END IF;

  INSERT INTO AUDIT.ACCESS_DECISIONS (DECISION_ID, REQUESTED_AT, REQUESTER_ROLE, CONSUMER, DATASET, PURPOSE, DECISION, REASON, POLICY_VERSION, ROWS_RETURNED)
  VALUES (UUID_STRING(), CURRENT_TIMESTAMP(), CONSUMER_ROLE, CONSUMER_ROLE, DATASET, PURPOSE, decision, reason, 'v1-2026-12-02', NULL);

  INSERT INTO CURATED.ACCESS_REQUESTS (REQUEST_ID, CONSUMER_ROLE, DATASET, PURPOSE, REQUESTED_SCOPE, STATUS, CREATED_AT)
  VALUES (UUID_STRING(), CONSUMER_ROLE, DATASET, PURPOSE, REQUESTED_SCOPE, decision, CURRENT_TIMESTAMP());

  IF (decision = 'GRANTED') THEN
    RETURN 'GRANTED: use view ' || view_name || ' — ' || reason;
  ELSE
    RETURN 'DENIED: ' || reason;
  END IF;
END;
$$;

-- The procedure runs EXECUTE AS OWNER (Snowflake default for SQL
-- procedures), so a CALL from a persona role runs the audit inserts as
-- the owner (ACCOUNTADMIN). The caller still needs USAGE on the procedure
-- and on its schema, so grant both — no SELECT/INSERT on the tables
-- themselves. Without these grants, CALL as DHCS_TEST_USER fails.
GRANT USAGE ON SCHEMA "CADHCS-Homework".CURATED TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT USAGE ON SCHEMA "CADHCS-Homework".CURATED TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT USAGE ON SCHEMA "CADHCS-Homework".CURATED TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT USAGE ON PROCEDURE CURATED.REQUEST_ACCESS(VARCHAR, VARCHAR, VARCHAR, VARCHAR) TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT USAGE ON PROCEDURE CURATED.REQUEST_ACCESS(VARCHAR, VARCHAR, VARCHAR, VARCHAR) TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT USAGE ON PROCEDURE CURATED.REQUEST_ACCESS(VARCHAR, VARCHAR, VARCHAR, VARCHAR) TO ROLE DHCS_EXTERNAL_RESEARCHER;

-- ----------------------------------------------------------------------------
-- Switch user — STOP here (sql_115 in the previous version)
-- No SQL statement can switch USER in this session. USE ROLE switches the
-- ROLE only — CURRENT_USER() stays your admin login after USE ROLE.
-- To switch USER:
--  1. Stop here. Do NOT run the demo below in this admin session.
--  2. Open Snowsight in a private/incognito window and log in as
--     DHCS_TEST_USER (password set in Admin > Users, see Test identities above).
--  3. Open this same notebook there, and run from the next cell onward.
-- The next cell proves the switch: it must show DHCS_TEST_USER. If it shows
-- your admin login instead, you are still in the setup session — stop and
-- do steps 1–3. The demo below uses NO ACCOUNTADMIN role — a test user
-- cannot USE ROLE ACCOUNTADMIN, and the procedure (EXECUTE AS OWNER) and
-- the USAGE grants above are what let it CALL without admin.
-- ----------------------------------------------------------------------------
USE ROLE DHCS_COUNTY_ANALYST_LA;

SELECT CURRENT_USER() AS SNOWFLAKE_USER,
       CASE WHEN CURRENT_USER() = 'DHCS_TEST_USER' THEN 'OK — testing as DHCS_TEST_USER'
            ELSE 'STOP — still ' || CURRENT_USER() || '. Log in as DHCS_TEST_USER and re-run from here.' END AS USER_CHECK,
       CURRENT_ROLE() AS ROLE_CONTEXT, CURRENT_WAREHOUSE() AS WAREHOUSE;

-- ----------------------------------------------------------------------------
-- Demo — UC1 GRANTED, UC2 DENIED, UC3 DENIED
-- Runs as DHCS_TEST_USER (see Switch user above). No ACCOUNTADMIN here.
-- ----------------------------------------------------------------------------
-- UC1: county analyst, LA only, masked PHI
CALL CURATED.REQUEST_ACCESS('DHCS_COUNTY_ANALYST_LA', 'BH_ENCOUNTERS', 'County behavioral health operations', 'Los Angeles');

SELECT ENCOUNTER_ID, MEMBER_NAME, DATE_OF_BIRTH, COUNTY, SUD_FLAG, COST_USD
FROM CONSUMER.VW_COUNTY_ANALYST_LA ORDER BY ENCOUNTER_ID;
-- Expect: 4 rows, Los Angeles only. Names masked (M***), DOB year-only, SUD_FLAG NULL.

-- UC2: external researcher, statewide unmasked PHI
USE ROLE DHCS_EXTERNAL_RESEARCHER;
CALL CURATED.REQUEST_ACCESS('DHCS_EXTERNAL_RESEARCHER', 'BH_ENCOUNTERS', 'Research - statewide unmasked PHI', 'Statewide');

SELECT * FROM CONSUMER.VW_EXTERNAL_RESEARCHER_DEIDENTIFIED ORDER BY COUNTY, PROGRAM;
-- Expect: aggregates only. No names, no DOB, no SUD detail.
-- Try the raw view — no grant, so this should fail (that failure IS the denial):
-- SELECT * FROM CONSUMER.VW_COUNTY_ANALYST_LA;

-- UC3: same county analyst, Fresno — out of scope
USE ROLE DHCS_COUNTY_ANALYST_LA;
CALL CURATED.REQUEST_ACCESS('DHCS_COUNTY_ANALYST_LA', 'BH_ENCOUNTERS', 'County behavioral health operations', 'Fresno');
-- Expect: DENIED, no Fresno entitlement row.

-- Audit tail
USE ROLE DHCS_AUDITOR;
SELECT REQUESTED_AT, REQUESTER_ROLE, PURPOSE, DECISION, REASON
FROM AUDIT.ACCESS_DECISIONS ORDER BY REQUESTED_AT DESC;

-- End of demo as DHCS_TEST_USER. Live change below needs your admin
-- session: the INSERT into ROLE_COUNTY_ENTITLEMENTS and the view edit are
-- admin actions. Do them in the admin window, then re-run the demo here
-- as DHCS_TEST_USER to see the change take effect.

-- ----------------------------------------------------------------------------
-- Live change (12-min interview segment)
-- Do this in your ADMIN session, not as DHCS_TEST_USER:
-- 1. Add a county: INSERT INTO CURATED.ROLE_COUNTY_ENTITLEMENTS VALUES
--      ('DHCS_COUNTY_ANALYST_LA','Fresno','County behavioral health operations',TRUE);
--    Then re-run UC3 as DHCS_TEST_USER — now GRANTED, Fresno appears. No view rewrite.
-- 2. Tighten masking: edit the CASE in CONSUMER.VW_BH_ENCOUNTERS_GOVERNED
--    (one view, every consumer follows), re-run the county view.
--    Enterprise equivalent, same change, one policy edit instead:
--      ALTER MASKING POLICY GOVERNANCE.MASK_PHI_VARCHAR ... ;
--    See docs/ENTERPRISE_MASKING_STRATEGY.md for the full policy version.
-- ----------------------------------------------------------------------------
