-- CA-DHCS Homework — 06_synthea_curated_and_reporting.sql
-- Build the curated mart + the three persona reporting views from Synthea.
-- Run AFTER sql/05 (load). Run as ACCOUNTADMIN.
-- No finance reporting — COST_USD stays in the mart but is NOT in any reporting view.

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

-- ---------------------------------------------------------------------------
-- 1. ICD-10 mapping — description keyword -> ICD-10, Part 2 flag.
--    Mapping by keyword, not by a SNOMED code we have not verified.
--    Unmapped descriptions fail closed (NULL, NEEDS_REVIEW in the mart query below).
-- ---------------------------------------------------------------------------
DELETE FROM CURATED.ICD10_MAP;

INSERT INTO CURATED.ICD10_MAP (DESCRIPTION_KEYWORD, ICD10_CODE, ICD10_DESCRIPTION, IS_PART2) VALUES
  ('depress',  'F32.1', 'Major depressive disorder, single episode, moderate', FALSE),
  ('alcohol',  'F10.20', 'Alcohol use, unspecified, uncomplicated', TRUE),
  ('opioid',   'F11.20', 'Opioid use, unspecified, uncomplicated', TRUE),
  ('anxiety',  'F41.1', 'Generalized anxiety disorder', FALSE),
  ('schizophrenia', 'F20.9', 'Schizophrenia, unspecified', FALSE),
  ('bipolar',  'F31.9', 'Bipolar disorder, unspecified', FALSE),
  ('post-traumatic', 'F43.12', 'Post-traumatic stress disorder, chronic', FALSE),
  ('ptsd',     'F43.12', 'Post-traumatic stress disorder, chronic', FALSE),
  ('substance', 'F19.20', 'Other psychoactive substance use, uncomplicated', TRUE),
  ('drug abuse', 'F19.20', 'Other psychoactive substance use, uncomplicated', TRUE),
  ('cannabis', 'F12.20', 'Cannabis use, unspecified, uncomplicated', TRUE),
  ('cocaine',  'F14.20', 'Cocaine use, unspecified, uncomplicated', TRUE);

-- ---------------------------------------------------------------------------
-- 2. Curated mart: BH_ENCOUNTERS_SYNTH
--    Member + Eligibility (Medicaid payer — CHECK the payer name first,
--    see docs/SYNTHEA_MAPPING.md) + Claims + Clinical + ICD-10 map.
--    Replace 'Medicaid' below with the actual payer NAME from
--    SELECT NAME FROM RAW.SYNTHEA_PAYERS — do not guess it.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TABLE CURATED.BH_ENCOUNTERS_SYNTH AS
SELECT
  c.ID AS ENCOUNTER_ID,
  p.ID AS MEMBER_ID,
  p.FIRST || ' ' || p.LAST AS MEMBER_NAME,
  p.BIRTHDATE AS DATE_OF_BIRTH,
  p.COUNTY AS COUNTY,
  CASE
    WHEN m.IS_PART2 THEN 'Substance Use'
    WHEN m.ICD10_CODE IN ('F32.1','F41.1','F20.9','F31.9','F43.12') THEN 'Behavioral Health'
    ELSE 'General'
  END AS PROGRAM,
  m.ICD10_CODE AS DIAGNOSIS_CODE,
  CASE WHEN m.IS_PART2 THEN 'Y' ELSE 'N' END AS SUD_FLAG,
  DATE(c.SERVICE_DATE) AS SERVICE_DATE,
  'Synthea Provider' AS PROVIDER_NAME,
  COALESCE(e.TOTAL_CLAIM_COST, c.OUTSTANDING1, 0) AS COST_USD,
  m.IS_PART2 AS IS_PART2_FLAG,
  CASE WHEN m.ICD10_CODE IS NULL THEN TRUE ELSE FALSE END AS NEEDS_REVIEW
FROM RAW.SYNTHEA_CLAIMS c
JOIN RAW.SYNTHEA_PATIENTS p
  ON p.ID = c.PATIENT_ID
JOIN RAW.SYNTHEA_PAYER_TRANSITIONS pt
  ON pt.PATIENT_ID = p.ID
JOIN RAW.SYNTHEA_PAYERS pay
  ON pay.ID = pt.PAYER_ID
  AND pay.NAME ILIKE '%Medicaid%'
LEFT JOIN RAW.SYNTHEA_ENCOUNTERS e
  ON e.ID = c.ID
LEFT JOIN RAW.SYNTHEA_CONDITIONS cond
  ON cond.PATIENT_ID = p.ID
LEFT JOIN CURATED.ICD10_MAP m
  ON LOWER(COALESCE(cond.DESCRIPTION, '')) LIKE '%' || LOWER(m.DESCRIPTION_KEYWORD) || '%';

-- Tags — same chain as the seed table: column tag -> masking policy -> role.
ALTER TABLE CURATED.BH_ENCOUNTERS_SYNTH
  ALTER COLUMN MEMBER_ID SET TAG GOVERNANCE.PHI = 'YES', GOVERNANCE.PII = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS_SYNTH
  ALTER COLUMN MEMBER_NAME SET TAG GOVERNANCE.PHI = 'YES', GOVERNANCE.PII = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS_SYNTH
  ALTER COLUMN DATE_OF_BIRTH SET TAG GOVERNANCE.PHI = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS_SYNTH
  ALTER COLUMN DIAGNOSIS_CODE SET TAG GOVERNANCE.PHI = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS_SYNTH
  ALTER COLUMN SUD_FLAG SET TAG GOVERNANCE.PART2 = 'YES', GOVERNANCE.PHI = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS_SYNTH
  ALTER COLUMN COUNTY SET TAG GOVERNANCE.NON_SENSITIVE = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS_SYNTH
  ALTER COLUMN PROGRAM SET TAG GOVERNANCE.NON_SENSITIVE = 'YES';

-- Row access policy — same policy, same entitlements table. No second policy.
ALTER TABLE CURATED.BH_ENCOUNTERS_SYNTH
  ADD ROW ACCESS POLICY GOVERNANCE.RAP_COUNTY_SCOPE ON (COUNTY);

-- ---------------------------------------------------------------------------
-- 3. Reporting views — CONSUMER schema, secure, on top of the curated mart
--    so row policy + masking still apply. No MEMBER_ID in the ICD view.
--    No finance in any view.
-- ---------------------------------------------------------------------------

-- 1) Membership counts
CREATE OR REPLACE SECURE VIEW CONSUMER.VW_MEMBERSHIP_COUNTS AS
SELECT
  COUNTY,
  DATE_TRUNC('YEAR', SERVICE_DATE) AS YEAR,
  COUNT(DISTINCT MEMBER_ID) AS MEMBER_COUNT
FROM CURATED.BH_ENCOUNTERS_SYNTH
GROUP BY COUNTY, DATE_TRUNC('YEAR', SERVICE_DATE);

-- 2) Claim volume
CREATE OR REPLACE SECURE VIEW CONSUMER.VW_CLAIM_VOLUME AS
SELECT
  COUNTY,
  PROGRAM,
  DATE_TRUNC('MONTH', SERVICE_DATE) AS MONTH,
  COUNT(*) AS CLAIM_COUNT,
  COUNT(DISTINCT MEMBER_ID) AS DISTINCT_MEMBERS
FROM CURATED.BH_ENCOUNTERS_SYNTH
GROUP BY COUNTY, PROGRAM, DATE_TRUNC('MONTH', SERVICE_DATE);

-- 3) ICD codes — aggregate only, no member linkage. Code + count is reportable;
--    code + member is PHI. SUD codes are included as counts only, with IS_PART2 flagged.
CREATE OR REPLACE SECURE VIEW CONSUMER.VW_ICD_COUNTS AS
SELECT
  DIAGNOSIS_CODE AS ICD10_CODE,
  IS_PART2_FLAG AS IS_PART2,
  COUNT(*) AS CLAIM_COUNT,
  COUNT(DISTINCT MEMBER_ID) AS DISTINCT_MEMBERS
FROM CURATED.BH_ENCOUNTERS_SYNTH
WHERE DIAGNOSIS_CODE IS NOT NULL
GROUP BY DIAGNOSIS_CODE, IS_PART2_FLAG
ORDER BY CLAIM_COUNT DESC;

-- Grants for the reporting views (same pattern as views.tf — add these
-- to Terraform grants.tf if you want them managed, or run here for the demo):
GRANT SELECT ON VIEW CONSUMER.VW_MEMBERSHIP_COUNTS TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_MEMBERSHIP_COUNTS TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_MEMBERSHIP_COUNTS TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT SELECT ON VIEW CONSUMER.VW_CLAIM_VOLUME TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_CLAIM_VOLUME TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_CLAIM_VOLUME TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT SELECT ON VIEW CONSUMER.VW_ICD_COUNTS TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_ICD_COUNTS TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_ICD_COUNTS TO ROLE DHCS_EXTERNAL_RESEARCHER;

-- Verify — run as each role in the demo:
-- USE ROLE DHCS_COUNTY_ANALYST_LA;
-- SELECT * FROM CONSUMER.VW_MEMBERSHIP_COUNTS ORDER BY COUNTY, YEAR;
-- SELECT * FROM CONSUMER.VW_CLAIM_VOLUME ORDER BY COUNTY, PROGRAM, MONTH;
-- SELECT * FROM CONSUMER.VW_ICD_COUNTS;
-- Expect: county sees LA only in the first two views; ICD view shows
-- codes + counts, no member names, SUD codes present as counts with IS_PART2=TRUE.
SELECT 'BH_ENCOUNTERS_SYNTH rows:' AS CHECK_NAME, COUNT(*) AS N FROM CURATED.BH_ENCOUNTERS_SYNTH;
SELECT 'Unmapped ICD (NEEDS_REVIEW):' AS CHECK_NAME, COUNT(*) AS N FROM CURATED.BH_ENCOUNTERS_SYNTH WHERE NEEDS_REVIEW = TRUE;
SELECT 'Part 2 rows:' AS CHECK_NAME, COUNT(*) AS N FROM CURATED.BH_ENCOUNTERS_SYNTH WHERE SUD_FLAG = 'Y';
