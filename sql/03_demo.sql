-- CA-DHCS Homework — 03_demo.sql
-- 10-minute demo script for the review (Director of Engineering + Lead Enterprise Architect).
-- Run top to bottom in Snowsight. Start the warehouse first.
-- Expected: UC1 granted + masked, UC2 denied, UC3 denied (out-of-scope county).

USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

-- --- UC1 GRANTED: county analyst, LA only, masked PHI ---
CALL CURATED.REQUEST_ACCESS('DHCS_COUNTY_ANALYST_LA', 'BH_ENCOUNTERS', 'County behavioral health operations', 'Los Angeles');

USE ROLE DHCS_COUNTY_ANALYST_LA;
SELECT ENCOUNTER_ID, MEMBER_NAME, DATE_OF_BIRTH, COUNTY, SUD_FLAG, COST_USD
FROM CONSUMER.VW_COUNTY_ANALYST_LA
ORDER BY ENCOUNTER_ID;
-- Expect: 4 rows, all Los Angeles. MEMBER_NAME masked (M***), DOB year-only, SUD_FLAG NULL.

-- --- UC2 DENIED: external researcher, statewide unmasked PHI ---
CALL CURATED.REQUEST_ACCESS('DHCS_EXTERNAL_RESEARCHER', 'BH_ENCOUNTERS', 'Research - statewide unmasked PHI', 'Statewide');

USE ROLE DHCS_EXTERNAL_RESEARCHER;
SELECT * FROM CONSUMER.VW_EXTERNAL_RESEARCHER_DEIDENTIFIED ORDER BY COUNTY, PROGRAM;
-- Expect: aggregates only, no names, no DOB, no SUD detail.
-- If they try the raw view, they have no grant — that is the denial, demonstrable:
-- SELECT * FROM CONSUMER.VW_COUNTY_ANALYST_LA; -- should fail: insufficient privileges.

-- --- UC3 DENIED: same county analyst, Fresno (out of scope) ---
CALL CURATED.REQUEST_ACCESS('DHCS_COUNTY_ANALYST_LA', 'BH_ENCOUNTERS', 'County behavioral health operations', 'Fresno');
-- Expect: DENIED, no Fresno entitlement row.

-- --- Audit tail (as auditor) ---
USE ROLE DHCS_AUDITOR;
SELECT REQUESTED_AT, REQUESTER_ROLE, PURPOSE, DECISION, REASON
FROM AUDIT.ACCESS_DECISIONS
ORDER BY REQUESTED_AT DESC;

-- --- State view (for contrast, if asked) ---
USE ROLE DHCS_STATE_PROGRAM_ANALYST;
SELECT ENCOUNTER_ID, MEMBER_NAME, DATE_OF_BIRTH, COUNTY, SUD_FLAG
FROM CONSUMER.VW_STATE_PROGRAM_ANALYST
ORDER BY ENCOUNTER_ID;
-- Expect: 12 rows, statewide, names/DOB visible, SUD_FLAG NULL (Part 2 suppressed).

USE ROLE ACCOUNTADMIN;
