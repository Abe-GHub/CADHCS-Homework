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
