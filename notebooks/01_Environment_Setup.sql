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
