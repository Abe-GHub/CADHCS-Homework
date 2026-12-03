-- ============================================================================
-- DEMO_CADHCS — CA-DHCS Homework Demo, run as DHCS_TEST_USER
-- Snowsight Notebook, SQL only. Separate notebook from DHCS_Access_Slice.
-- Prerequisite: run DHCS_Access_Slice.ipynb first, as ACCOUNTADMIN, top to
-- bottom (setup, schema, data, grants, SCIM, test users, REQUEST_ACCESS).
-- Then STOP in the admin session and switch USER here:
--  1. Set the DHCS_TEST_USER password (Admin > Users, in Snowsight).
--  2. Open Snowsight in a private/incognito window, log in as DHCS_TEST_USER.
--  3. Open DEMO_CADHCS.ipynb there and run it top to bottom.
-- No SQL statement can switch user in-session — this notebook split IS the
-- switch. USE ROLE switches role only; CURRENT_USER() proves the user.
-- No ACCOUNTADMIN in this notebook. A test user cannot USE ROLE ACCOUNTADMIN.
-- The procedure runs EXECUTE AS OWNER, and the persona roles have USAGE on
-- it and on CURATED — that is what lets this user CALL without admin.
-- ============================================================================

USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

-- ----------------------------------------------------------------------------
-- Switch user — verify here, first
-- This cell must show DHCS_TEST_USER. If it shows your admin login instead,
-- you are still in the setup session — stop, log in as DHCS_TEST_USER in a
-- private/incognito window, and re-run this notebook there.
-- ----------------------------------------------------------------------------
USE ROLE DHCS_COUNTY_ANALYST_LA;

SELECT CURRENT_USER() AS SNOWFLAKE_USER,
       CASE WHEN CURRENT_USER() = 'DHCS_TEST_USER' THEN 'OK — testing as DHCS_TEST_USER'
            ELSE 'STOP — still ' || CURRENT_USER() || '. Log in as DHCS_TEST_USER and re-run this notebook.' END AS USER_CHECK,
       CURRENT_ROLE() AS ROLE_CONTEXT, CURRENT_WAREHOUSE() AS WAREHOUSE;

-- ----------------------------------------------------------------------------
-- Demo — UC1 GRANTED, UC2 DENIED, UC3 DENIED
-- Runs as DHCS_TEST_USER. No ACCOUNTADMIN here.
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

-- ----------------------------------------------------------------------------
-- Live change (12-min interview segment)
-- Do this in your ADMIN session, not as DHCS_TEST_USER:
-- 1. Add a county: INSERT INTO CURATED.ROLE_COUNTY_ENTITLEMENTS VALUES
--      ('DHCS_COUNTY_ANALYST_LA','Fresno','County behavioral health operations',TRUE);
--    Then re-run UC3 in this notebook — now GRANTED, Fresno appears. No view rewrite.
-- 2. Tighten masking: edit the CASE in CONSUMER.VW_BH_ENCOUNTERS_GOVERNED
--    (one view, every consumer follows), re-run the county view.
--    Enterprise equivalent, same change, one policy edit instead:
--      ALTER MASKING POLICY GOVERNANCE.MASK_PHI_VARCHAR ... ;
--    See docs/ENTERPRISE_MASKING_STRATEGY.md for the full policy version.
-- ----------------------------------------------------------------------------
