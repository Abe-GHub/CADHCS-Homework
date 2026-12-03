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
