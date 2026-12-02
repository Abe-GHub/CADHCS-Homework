# SCIM Mapping — IdP Groups → Snowflake Roles

Terraform creates the Snowflake side only (`terraform/scim.tf`):
`DHCS_SCIM_AZURE` (or OKTA / GENERIC), `run_as_role = AAD_PROVISIONER`
(or `OKTA_PROVISIONER` / `GENERIC_SCIM_PROVISIONER`).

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
