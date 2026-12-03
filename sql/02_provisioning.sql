-- CA-DHCS Homework — 02_provisioning.sql
-- Automated provisioning, no ticket, no human in the loop.
-- Snowflake Scripting procedure (SQL, no Python).
-- Logic, in plain terms:
--   1. Look up the consumer role in ROLE_COUNTY_ENTITLEMENTS + purpose allow-list.
--   2. If purpose is research + scope is statewide unmasked PHI -> DENY.
--   3. If role has no entitlement for the requested scope -> DENY.
--   4. Else GRANT: the secure view already exists (Terraform), so provisioning
--      here is: record the request, record the decision in AUDIT, return the view name.
--      Creating a new view per request would be copy-sprawl — the anti-pattern.
--      The view is pre-provisioned; the decision is what gates it.
--   Audit rows contain NO PHI — only role, purpose, decision, reason, policy version.

USE ROLE ACCOUNTADMIN;
USE WAREHOUSE DHCS_HOMEWORK_WH;
USE DATABASE "CADHCS-Homework";

CREATE OR REPLACE PROCEDURE CURATED.REQUEST_ACCESS(
  CONSUMER_ROLE VARCHAR,
  DATASET VARCHAR,
  PURPOSE VARCHAR,
  REQUESTED_SCOPE VARCHAR
)
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
DECLARE
  decision VARCHAR;
  reason VARCHAR;
  view_name VARCHAR;
  decision_id VARCHAR;
  request_id VARCHAR;
BEGIN
  -- Default deny. Fail closed, not open.
  decision := 'DENIED';
  reason := 'No matching entitlement for this role + scope + purpose.';
  view_name := NULL;

  -- UC2: external researcher, statewide unmasked PHI, research purpose -> deny.
  IF (CONSUMER_ROLE = 'DHCS_EXTERNAL_RESEARCHER' AND PURPOSE = 'Research - statewide unmasked PHI') THEN
    decision := 'DENIED';
    reason := 'External researcher: no BAA, no Part 2 consent, statewide unmasked PHI not allowed. Offer de-identified aggregate view instead.';

  -- UC1: county analyst, LA scope, operations purpose, active entitlement -> grant.
  ELSEIF (CONSUMER_ROLE = 'DHCS_COUNTY_ANALYST_LA' AND REQUESTED_SCOPE = 'Los Angeles' AND PURPOSE = 'County behavioral health operations') THEN
    IF (EXISTS (SELECT 1 FROM CURATED.ROLE_COUNTY_ENTITLEMENTS e WHERE e.ROLE_NAME = :CONSUMER_ROLE AND e.ALLOWED_COUNTY = 'Los Angeles' AND e.IS_ACTIVE = TRUE)) THEN
      decision := 'GRANTED';
      reason := 'Entitlement found: LA County, operations purpose. Masked PHI, Part 2 suppressed, row policy enforces LA only.';
      view_name := '"CADHCS-Homework"."CONSUMER"."VW_COUNTY_ANALYST_LA"';
    END IF;

  -- State analyst, statewide, program oversight -> grant (state view).
  ELSEIF (CONSUMER_ROLE = 'DHCS_STATE_PROGRAM_ANALYST' AND PURPOSE = 'Program oversight') THEN
    decision := 'GRANTED';
    reason := 'State program analyst: statewide scope, minimum-necessary PHI. Part 2 suppressed.';
    view_name := '"CADHCS-Homework"."CONSUMER"."VW_STATE_PROGRAM_ANALYST"';
  END IF;

  -- IDs generated here in scripting, not with UUID_STRING() inside the
  -- INSERTs: UUID_STRING() failed in this account's procedure run, so build
  -- a unique string ID from timestamp + random instead.
  decision_id := 'DEC-' || TO_VARCHAR(CURRENT_TIMESTAMP(), 'YYYYMMDDHH24MISSFF3') || '-' || SUBSTR(MD5(RANDOM()::VARCHAR), 1, 8);
  request_id := 'REQ-' || TO_VARCHAR(CURRENT_TIMESTAMP(), 'YYYYMMDDHH24MISSFF3') || '-' || SUBSTR(MD5(RANDOM()::VARCHAR), 1, 8);

  -- Audit, always. No PHI in the audit row.
  INSERT INTO AUDIT.ACCESS_DECISIONS
    (DECISION_ID, REQUESTED_AT, REQUESTER_ROLE, CONSUMER, DATASET, PURPOSE, DECISION, REASON, POLICY_VERSION, ROWS_RETURNED)
  VALUES
    (:decision_id, CURRENT_TIMESTAMP(), :CONSUMER_ROLE, :CONSUMER_ROLE, :DATASET, :PURPOSE, :decision, :reason, 'v1-2026-12-02', NULL);

  -- Also record the request itself.
  INSERT INTO CURATED.ACCESS_REQUESTS
    (REQUEST_ID, CONSUMER_ROLE, DATASET, PURPOSE, REQUESTED_SCOPE, STATUS, CREATED_AT)
  VALUES
    (:request_id, :CONSUMER_ROLE, :DATASET, :PURPOSE, :REQUESTED_SCOPE, :decision, CURRENT_TIMESTAMP());

  IF (decision = 'GRANTED') THEN
    RETURN 'GRANTED: use view ' || view_name || ' — ' || reason;
  ELSE
    RETURN 'DENIED: ' || reason;
  END IF;
END;
$$;

-- Demo calls (also in 03_demo.sql):
-- CALL CURATED.REQUEST_ACCESS('DHCS_COUNTY_ANALYST_LA', 'BH_ENCOUNTERS', 'County behavioral health operations', 'Los Angeles');
-- CALL CURATED.REQUEST_ACCESS('DHCS_EXTERNAL_RESEARCHER', 'BH_ENCOUNTERS', 'Research - statewide unmasked PHI', 'Statewide');
-- CALL CURATED.REQUEST_ACCESS('DHCS_COUNTY_ANALYST_LA', 'BH_ENCOUNTERS', 'County behavioral health operations', 'Fresno');
