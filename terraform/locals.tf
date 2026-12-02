# SCIM run_as_role must match the client. These are Snowflake system roles.
# Do not create them — Snowflake provides them.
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
