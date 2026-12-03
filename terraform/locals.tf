# SCIM run_as_role must match the client.
# CORRECTION (Dec 3, live error on sql_096, fixed with Snowflake Cortex):
# these are NOT system-provided roles — the provisioner role must be
# created FIRST, with CREATE USER / CREATE ROLE on the account, and granted
# to ACCOUNTADMIN, before the SCIM integration references it in run_as_role.
# See terraform/scim.tf and notebooks/04 (SCIM section).
locals {
  scim_run_as_role = {
    AZURE   = "AAD_PROVISIONER"
    OKTA    = "OKTA_PROVISIONER"
    GENERIC = "GENERIC_SCIM_PROVISIONER"
  }[var.scim_client]

  # Persona roles. No role inheritance across personas — deliberate.
  # A county analyst must never inherit state-wide scope by hierarchy.
  persona_roles = [
    "DHCS_STATE_PROGRAM_ANALYST",
    "DHCS_COUNTY_ANALYST_LA",
    "DHCS_EXTERNAL_RESEARCHER",
    "DHCS_PRIVACY_OFFICER",
    "DHCS_AUDITOR",
  ]

  # Roles allowed to see PHI unmasked in masking policies.
  # ACCOUNTADMIN is included ONLY for homework setup/testing.
  # In production, ACCOUNTADMIN must NOT be exempt — flag this in the interview.
  phi_unmasked_roles = ["DHCS_STATE_PROGRAM_ANALYST", "ACCOUNTADMIN"]
}
