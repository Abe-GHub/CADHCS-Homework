# 6. SCIM provisioning — Role to IAM for user provisioning
#
# What Terraform CAN do: create the Snowflake-side SCIM security integration.
# What Terraform CANNOT do: create the Entra ID / Okta enterprise app,
#   or generate the SCIM bearer token (that is a manual, secret step).
#   See docs/SCIM_MAPPING.md and README.md for the IdP steps.
#
# How it works:
#   IdP (Entra ID / Okta) -> SCIM -> Snowflake
#   IdP groups sync to Snowflake. Users are created in Snowflake with
#   the SCIM provisioner role as owner. Group membership then maps to
#   Snowflake roles via the mapping in docs/SCIM_MAPPING.md.
#   Example: Entra group "DHCS-County-Analyst-LA" -> role DHCS_COUNTY_ANALYST_LA.
#   No one gets a role by a manual GRANT in production — SCIM is the only path.
#   The demo grants in roles.tf (admin_user_name) are homework-only.
#
# Token (manual, after apply):
#   USE ROLE ACCOUNTADMIN;
#   SELECT SYSTEM$GENERATE_SCIM_ACCESS_TOKEN('DHCS_SCIM_AZURE');
#   Paste the token + the SCIM endpoint from outputs into Entra ID.
#   The token is a secret. Never commit it. Rotate it if it leaks.

# CORRECTION (Dec 3, live error on notebook sql_096, fixed with Snowflake Cortex):
# the RUN_AS_ROLE must exist BEFORE the integration is created — the
# integration references the role by name. Create the provisioner role
# first, grant it CREATE USER / CREATE ROLE on the account (so SCIM can
# provision users and grant roles), grant it to ACCOUNTADMIN, then create
# the integration. The integration depends_on the role and its grants.
resource "snowflake_account_role" "scim_provisioner" {
  name    = local.scim_run_as_role
  comment = "SCIM provisioner role for ${var.scim_client}. Created before the SCIM integration — RUN_AS_ROLE must exist first. See docs/SCIM_MAPPING.md."
}

resource "snowflake_grant_privileges_to_account_role" "scim_provisioner_account" {
  privileges        = ["CREATE USER", "CREATE ROLE"]
  account_role_name = snowflake_account_role.scim_provisioner.name
  on_account        = true
}

resource "snowflake_grant_account_role" "scim_provisioner_to_accountadmin" {
  role_name        = snowflake_account_role.scim_provisioner.name
  parent_role_name = "ACCOUNTADMIN"
}

resource "snowflake_scim_integration" "dhcs_scim" {
  name         = "DHCS_SCIM_${upper(var.scim_client)}"
  enabled      = true
  scim_client  = var.scim_client
  run_as_role  = local.scim_run_as_role
  comment      = "CA-DHCS Homework SCIM. IdP groups -> Snowflake persona roles. See docs/SCIM_MAPPING.md."

  depends_on = [
    snowflake_account_role.scim_provisioner,
    snowflake_grant_privileges_to_account_role.scim_provisioner_account,
    snowflake_grant_account_role.scim_provisioner_to_accountadmin,
  ]
}
