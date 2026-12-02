-- CA-DHCS Homework — 01_seed_data.sql
-- Run in Snowsight as ACCOUNTADMIN, after `terraform apply`.
-- Synthetic data ONLY. Names are invented (Member 001, etc.). No real PHI/PII.
-- Warehouse: DHCS_HOMEWORK_WH

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

-- Entitlements: dynamic scope for RAP_COUNTY_SCOPE.
-- Add a county = INSERT one row. No view rewrite.
INSERT INTO CURATED.ROLE_COUNTY_ENTITLEMENTS (ROLE_NAME, ALLOWED_COUNTY, PURPOSE, IS_ACTIVE) VALUES
  ('DHCS_COUNTY_ANALYST_LA', 'Los Angeles', 'County behavioral health operations', TRUE);

-- State analyst is statewide by policy (not by entitlement rows).
-- External researcher has NO entitlement rows — that is why row policy denies them.

-- Synthetic encounters: 12 rows, 3 counties, 4 per county.
INSERT INTO CURATED.BH_ENCOUNTERS
  (ENCOUNTER_ID, MEMBER_ID, MEMBER_NAME, DATE_OF_BIRTH, COUNTY, PROGRAM, DIAGNOSIS_CODE, SUD_FLAG, SERVICE_DATE, PROVIDER_NAME, COST_USD)
VALUES
  ('E001', 'M001', 'Member Alpha One',   '1985-03-14', 'Los Angeles', 'Behavioral Health', 'F32.1', 'N', '2026-11-02', 'LA County Clinic A', 245.00),
  ('E002', 'M002', 'Member Alpha Two',   '1990-07-22', 'Los Angeles', 'Substance Use',     'F10.20', 'Y', '2026-11-03', 'LA County Clinic B', 310.50),
  ('E003', 'M003', 'Member Alpha Three', '1978-01-05', 'Los Angeles', 'Behavioral Health', 'F41.1', 'N', '2026-11-05', 'LA County Clinic A', 180.00),
  ('E004', 'M004', 'Member Alpha Four',  '2001-11-30', 'Los Angeles', 'Housing Support',  'Z59.0', 'N', '2026-11-06', 'LA County Clinic C',  95.75),
  ('E005', 'M005', 'Member Beta One',    '1982-05-18', 'Fresno',      'Behavioral Health', 'F32.1', 'N', '2026-11-02', 'Fresno Clinic A', 220.00),
  ('E006', 'M006', 'Member Beta Two',    '1995-09-09', 'Fresno',      'Substance Use',     'F10.20', 'Y', '2026-11-04', 'Fresno Clinic B', 295.00),
  ('E007', 'M007', 'Member Beta Three',  '1970-12-25', 'Fresno',      'Behavioral Health', 'F41.1', 'N', '2026-11-05', 'Fresno Clinic A', 175.25),
  ('E008', 'M008', 'Member Beta Four',   '2003-02-14', 'Fresno',      'Housing Support',  'Z59.0', 'N', '2026-11-07', 'Fresno Clinic C', 110.00),
  ('E009', 'M009', 'Member Gamma One',   '1988-08-08', 'Sacramento',  'Behavioral Health', 'F32.1', 'N', '2026-11-03', 'Sacramento Clinic A', 260.00),
  ('E010', 'M010', 'Member Gamma Two',   '1992-04-17', 'Sacramento',  'Substance Use',     'F10.20', 'Y', '2026-11-04', 'Sacramento Clinic B', 330.00),
  ('E011', 'M011', 'Member Gamma Three', '1975-06-21', 'Sacramento',  'Behavioral Health', 'F41.1', 'N', '2026-11-06', 'Sacramento Clinic A', 190.50),
  ('E012', 'M012', 'Member Gamma Four',  '2000-10-10', 'Sacramento',  'Housing Support',  'Z59.0', 'N', '2026-11-08', 'Sacramento Clinic C', 105.00);

SELECT 'Seeded encounters:' AS CHECK_NAME, COUNT(*) AS N FROM CURATED.BH_ENCOUNTERS;
SELECT 'Entitlements:' AS CHECK_NAME, COUNT(*) AS N FROM CURATED.ROLE_COUNTY_ENTITLEMENTS;
