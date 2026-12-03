# Masking Policy Strategy — Enterprise Design, Documented on Standard

## The edition problem, plainly

This notebook runs on **Snowflake Standard Edition**. Three things in the
original design do **not** run on Standard — Snowflake docs, editions matrix:

| Feature | Standard | Enterprise+ |
|---|---|---|
| Column-level security / masking policies | No | Yes |
| Row-level security / row access policies | No | Yes |
| Tag-based masking | No | Yes |
| Object tags (basic) | Partial — some features need Enterprise | Yes |
| Secure views, RBAC, roles/grants, stored procedures, SCIM | Yes | Yes |
| PHI / HIPAA / HITRUST compliance | No — needs **Business Critical** | Enterprise: No. Business Critical: Yes |

So the build uses **secure views** on Standard, and documents the masking
policy design in comments, in the same cell as the secure view that
implements it. The design decisions are the same; the enforcement mechanism
is the edition-constrained one.

Production DHCS PHI needs more than Enterprise: HIPAA/HITRUST support is
Business Critical or higher. Enterprise is the minimum for masking/row
policies; Business Critical is the minimum for production PHI. That is a
cost and compliance decision, not an architecture preference — say it in
the review.

## What runs on Standard (this notebook)

One governed secure view, `CONSUMER.VW_BH_ENCOUNTERS_GOVERNED`:

- **Masking:** `CASE WHEN CURRENT_ROLE() …` per column, in the view SELECT.
- **Row scope:** `WHERE … OR EXISTS (SELECT 1 FROM CURATED.ROLE_COUNTY_ENTITLEMENTS … CURRENT_ROLE() …)`.
- **Classification:** `GOVERNANCE.COLUMN_CLASSIFICATION` table (PHI/PII/PART2/NON_SENSITIVE per column), the Standard substitute for TAG objects.
- **Boundary:** no consumer role gets SELECT on `CURATED.BH_ENCOUNTERS`. The view is the only path. On Standard, that grant absence is the control.
- **Per-persona views** (`VW_COUNTY_ANALYST_LA`, `VW_STATE_PROGRAM_ANALYST`) are thin `SELECT * FROM VW_BH_ENCOUNTERS_GOVERNED` wrappers, so grants and the provisioning procedure can name one view per persona.

## What the masking policy version looks like (Enterprise)

Same rules, moved out of the view into policy objects. Tag → Policy → Role:

### 1. Tags
```sql
CREATE TAG GOVERNANCE.PHI COMMENT = 'Protected Health Information (HIPAA).';
CREATE TAG GOVERNANCE.PII COMMENT = 'Personally Identifiable Information.';
CREATE TAG GOVERNANCE.PART2 COMMENT = '42 CFR Part 2 — substance-use records.';
CREATE TAG GOVERNANCE.NON_SENSITIVE COMMENT = 'Non-PHI / non-PII.';
```

### 2. Masking policies — one per type, not one per column
```sql
CREATE MASKING POLICY GOVERNANCE.MASK_PHI_VARCHAR (val VARCHAR) RETURNS VARCHAR ->
  CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST','ACCOUNTADMIN') THEN val
       ELSE '***MASKED***' END;

CREATE MASKING POLICY GOVERNANCE.MASK_PHI_DATE (val DATE) RETURNS DATE ->
  CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST','ACCOUNTADMIN') THEN val
       WHEN CURRENT_ROLE() = 'DHCS_COUNTY_ANALYST_LA' THEN DATE_TRUNC('YEAR', val)
       ELSE NULL END;

CREATE MASKING POLICY GOVERNANCE.MASK_PII_VARCHAR (val VARCHAR) RETURNS VARCHAR ->
  CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST','ACCOUNTADMIN') THEN val
       WHEN CURRENT_ROLE() = 'DHCS_COUNTY_ANALYST_LA' THEN LEFT(val, 1) || '***'
       ELSE '***MASKED***' END;

CREATE MASKING POLICY GOVERNANCE.MASK_PART2_VARCHAR (val VARCHAR) RETURNS VARCHAR ->
  CASE WHEN CURRENT_ROLE() = 'ACCOUNTADMIN' THEN val ELSE NULL END;
```

### 3. Bind tag → policy, then column → tag
```sql
ALTER TAG GOVERNANCE.PHI SET MASKING POLICY GOVERNANCE.MASK_PHI_VARCHAR;
ALTER TAG GOVERNANCE.PII SET MASKING POLICY GOVERNANCE.MASK_PII_VARCHAR;
ALTER TAG GOVERNANCE.PART2 SET MASKING POLICY GOVERNANCE.MASK_PART2_VARCHAR;

ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN MEMBER_ID SET TAG GOVERNANCE.PHI = 'YES', GOVERNANCE.PII = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN MEMBER_NAME SET TAG GOVERNANCE.PHI = 'YES', GOVERNANCE.PII = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN DATE_OF_BIRTH SET TAG GOVERNANCE.PHI = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN DIAGNOSIS_CODE SET TAG GOVERNANCE.PHI = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN SUD_FLAG SET TAG GOVERNANCE.PART2 = 'YES', GOVERNANCE.PHI = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN PROVIDER_NAME SET TAG GOVERNANCE.PII = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN COUNTY SET TAG GOVERNANCE.NON_SENSITIVE = 'YES';
ALTER TABLE CURATED.BH_ENCOUNTERS ALTER COLUMN PROGRAM SET TAG GOVERNANCE.NON_SENSITIVE = 'YES';
```

### 4. Row access policy — same entitlements table, engine-enforced
```sql
CREATE ROW ACCESS POLICY GOVERNANCE.RAP_COUNTY_SCOPE (county_arg VARCHAR) RETURNS BOOLEAN ->
  CASE WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST','ACCOUNTADMIN') THEN TRUE
       WHEN EXISTS (SELECT 1 FROM "CADHCS-Homework".CURATED.ROLE_COUNTY_ENTITLEMENTS e
         WHERE e.ROLE_NAME = CURRENT_ROLE() AND e.ALLOWED_COUNTY = county_arg AND e.IS_ACTIVE = TRUE)
       THEN TRUE ELSE FALSE END;

ALTER TABLE CURATED.BH_ENCOUNTERS ADD ROW ACCESS POLICY GOVERNANCE.RAP_COUNTY_SCOPE ON (COUNTY);
```

On Enterprise, the secure views become thin `SELECT * FROM BH_ENCOUNTERS` — the
policy, not the view, does the masking and filtering. No view rewrite is
needed to add a column: tag it, and the policy follows.

## Migration path: Standard → Enterprise → Business Critical

1. **Standard (now):** secure view + classification table. Works, but view
   edits are the only way to change masking. Drift risk is real — say so.
2. **Enterprise:** keep the view, add the 4 masking policies + row policy
   above, tag the columns, then simplify the view to a plain SELECT.
   Verify: same demo queries return the same masked rows. The entitlements
   table, procedure, and audit table do not change.
3. **Business Critical (production PHI):** same policies, plus HIPAA/HITRUST
   controls, PrivateLink, Tri-Secret Secure / customer-managed keys, and the
   SIMM 5310-C / System Security Plan work from the brief. The policy design
   does not change; the compliance envelope around it does.

## What does NOT change across editions

- Personas and roles, entitlements table, `REQUEST_ACCESS` procedure,
  append-only audit (no PHI), SCIM group → role mapping, reporting views
  (aggregates only, no member linkage), and the grant/deny decisions.
- The ACCOUNTADMIN masking exemption is homework-setup only in every
  edition. It must not ship to production.
- Part 2 is suppressed for all consumers in this slice in every edition.
  A real system checks consent, not role alone — that is still cut, and
  still the first thing to build after the slice.
