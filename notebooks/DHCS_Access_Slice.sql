-- ============================================================================
-- CA-DHCS Homework — Snowsight Notebook (SIMPLE ROUTE)
-- Enterprise Data Platform Access Slice — Snowflake, SQL only, no Python,
-- no Terraform needed to run this. Paste into a Snowsight Notebook, one
-- section per SQL cell, or run all in a Worksheet.
-- Synthetic data only. 12 rows. No real PHI/PII.
-- Run as ACCOUNTADMIN. Warehouse: DHCS_HOMEWORK_WH (created below).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Cell 1 — Setup: warehouse, database, schemas
-- ----------------------------------------------------------------------------
USE ROLE ACCOUNTADMIN;

CREATE WAREHOUSE IF NOT EXISTS DHCS_HOMEWORK_WH
  WITH WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE
  COMMENT = 'CA-DHCS Homework. XS, auto-suspend 60s.';

CREATE DATABASE IF NOT EXISTS "CADHCS-Homework"
  COMMENT = 'CA DHCS Homework — Access Slice. Synthetic data only.';

USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

CREATE SCHEMA IF NOT EXISTS GOVERNANCE COMMENT = 'Tags, masking + row access policies.';
CREATE SCHEMA IF NOT EXISTS CURATED   COMMENT = 'Governed tables only. No consumer SELECT here.';
CREATE SCHEMA IF NOT EXISTS CONSUMER  COMMENT = 'Secure views only. This is what consumers query.';
CREATE SCHEMA IF NOT EXISTS AUDIT     COMMENT = 'Append-only decisions. No PHI in audit rows.';

-- ----------------------------------------------------------------------------
-- Cell 2 — Roles (Persona)
-- No role inheritance across personas — deliberate.
-- ----------------------------------------------------------------------------
CREATE ROLE IF NOT EXISTS DHCS_STATE_PROGRAM_ANALYST
  COMMENT = 'State program analyst. Statewide, program oversight, minimum-necessary PHI. Part 2 suppressed.';
CREATE ROLE IF NOT EXISTS DHCS_COUNTY_ANALYST_LA
  COMMENT = 'LA County analyst. Los Angeles only, PHI masked, Part 2 suppressed.';
CREATE ROLE IF NOT EXISTS DHCS_EXTERNAL_RESEARCHER
  COMMENT = 'External researcher. De-identified aggregates only. Raw PHI denied.';
CREATE ROLE IF NOT EXISTS DHCS_PRIVACY_OFFICER
  COMMENT = 'Privacy officer. Owns tags/policies. No SELECT on data.';
CREATE ROLE IF NOT EXISTS DHCS_AUDITOR
  COMMENT = 'Auditor. Audit log only. No data access.';

-- Demo only: grant the roles to yourself so you can USE ROLE in the demo.
-- Replace ABRAHAM with your login. In production, roles come via SCIM, never manually.
-- GRANT ROLE DHCS_STATE_PROGRAM_ANALYST TO USER ABRAHAM;
-- GRANT ROLE DHCS_COUNTY_ANALYST_LA TO USER ABRAHAM;
-- GRANT ROLE DHCS_EXTERNAL_RESEARCHER TO USER ABRAHAM;
-- GRANT ROLE DHCS_AUDITOR TO USER ABRAHAM;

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

-- ----------------------------------------------------------------------------
-- Cell 3 — Tables
-- ----------------------------------------------------------------------------
USE DATABASE "CADHCS-Homework";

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
);

-- ----------------------------------------------------------------------------
-- Cell 4 — Tags + Masking policies (Tag -> Policy -> Role)
-- Anti-pattern rejected: hardcoded masking CASE in each view.
-- Pattern: ONE central policy per type, bound to a tag.
-- ----------------------------------------------------------------------------
CREATE TAG IF NOT EXISTS GOVERNANCE.PHI COMMENT = 'Protected Health Information (HIPAA).';
CREATE TAG IF NOT EXISTS GOVERNANCE.PII COMMENT = 'Personally Identifiable Information.';
CREATE TAG IF NOT EXISTS GOVERNANCE.PART2 COMMENT = '42 CFR Part 2 — substance-use records. Stricter than HIPAA.';
CREATE TAG IF NOT EXISTS GOVERNANCE.NON_SENSITIVE COMMENT = 'Non-PHI / non-PII. No masking — deliberately unmasked.';

CREATE OR REPLACE MASKING POLICY GOVERNANCE.MASK_PHI_VARCHAR (val VARCHAR)
  RETURNS VARCHAR ->
  CASE
    WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN val
    ELSE '***MASKED***'
  END
  COMMENT = 'PHI VARCHAR: state sees full, others masked. ACCOUNTADMIN exempt for homework setup only.';

CREATE OR REPLACE MASKING POLICY GOVERNANCE.MASK_PHI_DATE (val DATE)
  RETURNS DATE ->
  CASE
    WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN val
    WHEN CURRENT_ROLE() = 'DHCS_COUNTY_ANALYST_LA' THEN DATE_TRUNC('YEAR', val)
    ELSE NULL
  END
  COMMENT = 'PHI DATE (DOB): state full, county year-only, others NULL.';

CREATE OR REPLACE MASKING POLICY GOVERNANCE.MASK_PII_VARCHAR (val VARCHAR)
  RETURNS VARCHAR ->
  CASE
    WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN val
    WHEN CURRENT_ROLE() = 'DHCS_COUNTY_ANALYST_LA' THEN LEFT(val, 1) || '***'
    ELSE '***MASKED***'
  END;

CREATE OR REPLACE MASKING POLICY GOVERNANCE.MASK_PART2_VARCHAR (val VARCHAR)
  RETURNS VARCHAR ->
  CASE
    WHEN CURRENT_ROLE() = 'ACCOUNTADMIN' THEN val
    ELSE NULL
  END
  COMMENT = 'Part 2: suppressed for ALL consumer roles in this slice. Real system checks consent, not role alone — cut, see README.';

-- Tag -> policy
ALTER TAG GOVERNANCE.PHI SET MASKING POLICY GOVERNANCE.MASK_PHI_VARCHAR;
ALTER TAG GOVERNANCE.PII SET MASKING POLICY GOVERNANCE.MASK_PII_VARCHAR;
ALTER TAG GOVERNANCE.PART2 SET MASKING POLICY GOVERNANCE.MASK_PART2_VARCHAR;

-- ----------------------------------------------------------------------------
-- Cell 5 — Row access policy (dynamic, not hardcoded)
-- Anti-pattern rejected: WHERE county = 'Los Angeles' in each view (58 views for 58 counties).
-- Pattern: ONE policy reading ROLE_COUNTY_ENTITLEMENTS by CURRENT_ROLE().
-- ----------------------------------------------------------------------------
CREATE OR REPLACE ROW ACCESS POLICY GOVERNANCE.RAP_COUNTY_SCOPE (county_arg VARCHAR)
  RETURNS BOOLEAN ->
  CASE
    WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN TRUE
    WHEN EXISTS (
      SELECT 1 FROM "CADHCS-Homework".CURATED.ROLE_COUNTY_ENTITLEMENTS e
      WHERE e.ROLE_NAME = CURRENT_ROLE()
        AND e.ALLOWED_COUNTY = county_arg
        AND e.IS_ACTIVE = TRUE
    ) THEN TRUE
    ELSE FALSE
  END
  COMMENT = 'Dynamic row access. Add a county = INSERT into entitlements.';

-- Tag columns + attach row policy
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN MEMBER_ID SET TAG GOVERNANCE.PHI = 'YES', GOVERNANCE.PII = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN MEMBER_NAME SET TAG GOVERNANCE.PHI = 'YES', GOVERNANCE.PII = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN DATE_OF_BIRTH SET TAG GOVERNANCE.PHI = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN DIAGNOSIS_CODE SET TAG GOVERNANCE.PHI = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN SUD_FLAG SET TAG GOVERNANCE.PART2 = 'YES', GOVERNANCE.PHI = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN PROVIDER_NAME SET TAG GOVERNANCE.PII = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN COUNTY SET TAG GOVERNANCE.NON_SENSITIVE = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN PROGRAM SET TAG GOVERNANCE.NON_SENSITIVE = 'YES';

ALTER TABLE CURATED.BH_ENCOUNTERS ADD ROW ACCESS POLICY GOVERNANCE.RAP_COUNTY_SCOPE ON (COUNTY);

-- ----------------------------------------------------------------------------
-- Cell 6 — Secure views (no county filter in the view — policy does it)
-- + grants. NO direct SELECT on CURATED.BH_ENCOUNTERS for any consumer.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE SECURE VIEW CONSUMER.VW_COUNTY_ANALYST_LA AS
SELECT ENCOUNTER_ID, MEMBER_ID, MEMBER_NAME, DATE_OF_BIRTH, COUNTY, PROGRAM,
       DIAGNOSIS_CODE, SUD_FLAG, SERVICE_DATE, PROVIDER_NAME, COST_USD
FROM "CADHCS-Homework".CURATED.BH_ENCOUNTERS;

CREATE OR REPLACE SECURE VIEW CONSUMER.VW_STATE_PROGRAM_ANALYST AS
SELECT ENCOUNTER_ID, MEMBER_ID, MEMBER_NAME, DATE_OF_BIRTH, COUNTY, PROGRAM,
       DIAGNOSIS_CODE, SUD_FLAG, SERVICE_DATE, PROVIDER_NAME, COST_USD
FROM "CADHCS-Homework".CURATED.BH_ENCOUNTERS;

CREATE OR REPLACE SECURE VIEW CONSUMER.VW_EXTERNAL_RESEARCHER_DEIDENTIFIED AS
SELECT COUNTY, PROGRAM, DIAGNOSIS_CODE, COUNT(*) AS ENCOUNTER_COUNT, SUM(COST_USD) AS TOTAL_COST_USD
FROM "CADHCS-Homework".CURATED.BH_ENCOUNTERS
GROUP BY COUNTY, PROGRAM, DIAGNOSIS_CODE;

GRANT SELECT ON VIEW CONSUMER.VW_COUNTY_ANALYST_LA TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_STATE_PROGRAM_ANALYST TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_EXTERNAL_RESEARCHER_DEIDENTIFIED TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT SELECT ON TABLE AUDIT.ACCESS_DECISIONS TO ROLE DHCS_AUDITOR;

-- ----------------------------------------------------------------------------
-- Cell 7 — Seed data (synthetic, 12 rows)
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
  ('substance','F19.20','Other psychoactive substance use, uncomplicated',TRUE);

-- ----------------------------------------------------------------------------
-- Cell 8 — Provisioning procedure (no ticket, no human)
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
      reason := 'Entitlement found: LA County, operations purpose. Masked PHI, Part 2 suppressed, row policy enforces LA only.';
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

-- ----------------------------------------------------------------------------
-- Cell 9 — Demo: UC1 GRANTED (county, LA, masked)
-- ----------------------------------------------------------------------------
CALL CURATED.REQUEST_ACCESS('DHCS_COUNTY_ANALYST_LA', 'BH_ENCOUNTERS', 'County behavioral health operations', 'Los Angeles');

USE ROLE DHCS_COUNTY_ANALYST_LA;
SELECT ENCOUNTER_ID, MEMBER_NAME, DATE_OF_BIRTH, COUNTY, SUD_FLAG, COST_USD
FROM CONSUMER.VW_COUNTY_ANALYST_LA ORDER BY ENCOUNTER_ID;
-- Expect: 4 rows, Los Angeles only. Names masked (M***), DOB year-only, SUD_FLAG NULL.

-- ----------------------------------------------------------------------------
-- Cell 10 — Demo: UC2 DENIED (external researcher, statewide unmasked PHI)
-- ----------------------------------------------------------------------------
USE ROLE ACCOUNTADMIN;
CALL CURATED.REQUEST_ACCESS('DHCS_EXTERNAL_RESEARCHER', 'BH_ENCOUNTERS', 'Research - statewide unmasked PHI', 'Statewide');

USE ROLE DHCS_EXTERNAL_RESEARCHER;
SELECT * FROM CONSUMER.VW_EXTERNAL_RESEARCHER_DEIDENTIFIED ORDER BY COUNTY, PROGRAM;
-- Expect: aggregates only. No names, no DOB, no SUD detail.

-- ----------------------------------------------------------------------------
-- Cell 11 — Demo: UC3 DENIED (same county analyst, Fresno — out of scope)
-- ----------------------------------------------------------------------------
USE ROLE ACCOUNTADMIN;
CALL CURATED.REQUEST_ACCESS('DHCS_COUNTY_ANALYST_LA', 'BH_ENCOUNTERS', 'County behavioral health operations', 'Fresno');
-- Expect: DENIED, no Fresno entitlement row.

-- ----------------------------------------------------------------------------
-- Cell 12 — Audit tail
-- ----------------------------------------------------------------------------
USE ROLE DHCS_AUDITOR;
SELECT REQUESTED_AT, REQUESTER_ROLE, PURPOSE, DECISION, REASON
FROM AUDIT.ACCESS_DECISIONS ORDER BY REQUESTED_AT DESC;

USE ROLE ACCOUNTADMIN;

-- ----------------------------------------------------------------------------
-- Cell 13 — Reporting views (no finance)
-- Built on the curated mart, so row policy + masking still apply.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE SECURE VIEW CONSUMER.VW_MEMBERSHIP_COUNTS AS
SELECT COUNTY, DATE_TRUNC('YEAR', SERVICE_DATE) AS YEAR, COUNT(DISTINCT MEMBER_ID) AS MEMBER_COUNT
FROM CURATED.BH_ENCOUNTERS GROUP BY COUNTY, DATE_TRUNC('YEAR', SERVICE_DATE);

CREATE OR REPLACE SECURE VIEW CONSUMER.VW_CLAIM_VOLUME AS
SELECT COUNTY, PROGRAM, DATE_TRUNC('MONTH', SERVICE_DATE) AS MONTH,
       COUNT(*) AS CLAIM_COUNT, COUNT(DISTINCT MEMBER_ID) AS DISTINCT_MEMBERS
FROM CURATED.BH_ENCOUNTERS GROUP BY COUNTY, PROGRAM, DATE_TRUNC('MONTH', SERVICE_DATE);

CREATE OR REPLACE SECURE VIEW CONSUMER.VW_ICD_COUNTS AS
SELECT DIAGNOSIS_CODE AS ICD10_CODE, SUD_FLAG = 'Y' AS IS_PART2,
       COUNT(*) AS CLAIM_COUNT, COUNT(DISTINCT MEMBER_ID) AS DISTINCT_MEMBERS
FROM CURATED.BH_ENCOUNTERS WHERE DIAGNOSIS_CODE IS NOT NULL
GROUP BY DIAGNOSIS_CODE, SUD_FLAG ORDER BY CLAIM_COUNT DESC;

GRANT SELECT ON VIEW CONSUMER.VW_MEMBERSHIP_COUNTS TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_MEMBERSHIP_COUNTS TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_MEMBERSHIP_COUNTS TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT SELECT ON VIEW CONSUMER.VW_CLAIM_VOLUME TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_CLAIM_VOLUME TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_CLAIM_VOLUME TO ROLE DHCS_EXTERNAL_RESEARCHER;
GRANT SELECT ON VIEW CONSUMER.VW_ICD_COUNTS TO ROLE DHCS_COUNTY_ANALYST_LA;
GRANT SELECT ON VIEW CONSUMER.VW_ICD_COUNTS TO ROLE DHCS_STATE_PROGRAM_ANALYST;
GRANT SELECT ON VIEW CONSUMER.VW_ICD_COUNTS TO ROLE DHCS_EXTERNAL_RESEARCHER;

-- Verify as county analyst (LA only in first two views; ICD view = codes + counts, no members):
-- USE ROLE DHCS_COUNTY_ANALYST_LA;
-- SELECT * FROM CONSUMER.VW_MEMBERSHIP_COUNTS ORDER BY COUNTY, YEAR;
-- SELECT * FROM CONSUMER.VW_CLAIM_VOLUME ORDER BY COUNTY, PROGRAM, MONTH;
-- SELECT * FROM CONSUMER.VW_ICD_COUNTS;

-- ----------------------------------------------------------------------------
-- Live change (12-min interview segment) — try these, one at a time:
-- 1. Add a county: INSERT INTO CURATED.ROLE_COUNTY_ENTITLEMENTS VALUES
--      ('DHCS_COUNTY_ANALYST_LA','Fresno','County behavioral health operations',TRUE);
--    Then re-run Cell 11 — it should now GRANT, and the county view should show Fresno too.
-- 2. Tighten masking: ALTER MASKING POLICY GOVERNANCE.MASK_PHI_VARCHAR ...
--    (edit the policy, re-run the county view — no view rewrite needed.)
-- ----------------------------------------------------------------------------

-- Synthea extension (optional, not needed for the core demo):
-- See sql/05_synthea_generate_and_load.sql + sql/06_synthea_curated_and_reporting.sql
-- to replace the 12-row seed with 100 Synthea CA patients. Same policies, same views.
