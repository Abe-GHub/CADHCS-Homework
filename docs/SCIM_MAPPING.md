# SCIM Mapping — IdP Groups → Snowflake Roles

Terraform creates the Snowflake side only (`terraform/scim.tf`):
`DHCS_SCIM_AZURE` (or OKTA / GENERIC), `run_as_role = AAD_PROVISIONER`
(or `OKTA_PROVISIONER` / `GENERIC_SCIM_PROVISIONER`).

**Step 0 — the provisioner role must exist first (correction, Dec 3).**
Notebook sql_096 failed because the SCIM integration references
`RUN_AS_ROLE = 'AAD_PROVISIONER'` and that role did not exist yet.
Snowflake Cortex's fix, now in the notebook and in Terraform:

```sql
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
```

Rule: any role named in `RUN_AS_ROLE` (or any role a resource references)
must be created before the resource that references it. In Terraform the
integration has an explicit `depends_on` on the provisioner role and its
grants. The earlier note that these were Snowflake system roles was wrong
— they are roles you create.

The IdP side is manual. There is no Terraform resource that can create
an Entra ID enterprise app or generate the SCIM bearer token for you.

## 1. Generate the token (Snowsight, ACCOUNTADMIN, after `terraform apply`)

```sql
USE ROLE ACCOUNTADMIN;
SELECT SYSTEM$GENERATE_SCIM_ACCESS_TOKEN('DHCS_SCIM_AZURE');
```

Copy the token immediately. It is shown once. Never commit it.
Rotate it with the same statement if it leaks.

## 2. SCIM endpoint

```
https://<your-account>.snowflakecomputing.com/scim/v2
```

Replace `<your-account>` with your account identifier.
Verify with: `SHOW SECURITY INTEGRATIONS;` / `DESCRIBE SECURITY INTEGRATION DHCS_SCIM_AZURE;`

## 3. Entra ID (Azure) — enterprise app steps

1. Entra ID → Enterprise applications → New application → Create your own →
   Integrate any other application (non-gallery).
2. Provisioning → Get started → Provisioning Mode: Automatic.
3. Admin Credentials:
   - Tenant URL: the SCIM endpoint above.
   - Secret Token: the token from step 1.
   - Test Connection → Save.
4. Mappings: Users and Groups. Keep the default Snowflake SCIM mappings.
   Do not map extra attributes carrying PHI.
5. Assign users/groups (below), then Start provisioning.

Okta is the same shape: Applications → Create App Integration → SCIM 2.0,
Base URL = SCIM endpoint, API token = token from step 1.

## 4. Group → Role mapping

| IdP group (Entra ID / Okta) | Snowflake role | Scope |
|---|---|---|
| DHCS-State-Program-Analyst | DHCS_STATE_PROGRAM_ANALYST | Statewide, PHI minimum-necessary, Part 2 suppressed |
| DHCS-County-Analyst-LA | DHCS_COUNTY_ANALYST_LA | Los Angeles only, PHI masked, Part 2 suppressed |
| DHCS-External-Researcher | DHCS_EXTERNAL_RESEARCHER | De-identified aggregates only |
| DHCS-Privacy-Officer | DHCS_PRIVACY_OFFICER | Policy/tag owner, no data SELECT |
| DHCS-Auditor | DHCS_AUDITOR | Audit log only |

In Snowflake SCIM, synced IdP groups become roles / role grants.
Do NOT also grant these roles manually in production — SCIM is the only path.
The `admin_user_name` grants in `terraform/roles.tf` are homework-only,
so you can `USE ROLE` in the demo before SCIM is wired up.

## 5. Deprovisioning

Removing a user from the IdP group deprovisions them in Snowflake on the
next SCIM sync. Their audit rows remain — audit is append-only and is not
deleted with the user. That is deliberate: revocation must not erase history.

## 6. What is faked in this slice

- No real IdP is connected in the homework account. The integration object
  exists; the Entra app steps above are untested against a live tenant.
- No password sync (Azure SCIM does not support it; Okta `sync_password`
  is off by default in this code).
- Group names above are the proposed names, not names already created
  in any tenant.
