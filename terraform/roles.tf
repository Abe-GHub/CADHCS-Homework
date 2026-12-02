# 2. Roles based on Persona (Segment 1)
#
# DHCS_STATE_PROGRAM_ANALYST — State program staff, program oversight.
#   Scope: statewide. Purpose: operations / program oversight.
#   PHI: unmasked, minimum-necessary columns only. Part 2: still suppressed (see policies.tf).
# DHCS_COUNTY_ANALYST_LA — County behavioral health, Los Angeles only.
#   Scope: Los Angeles county only, via entitlements table (dynamic, not hardcoded).
#   PHI: masked. PII: partial. Part 2: suppressed.
# DHCS_EXTERNAL_RESEARCHER — External research / oversight partner.
#   Scope: no row-level PHI. Only de-identified aggregate view.
#   Direct PHI request: DENIED (see sql/02_provisioning.sql, UC2).
# DHCS_PRIVACY_OFFICER — Policy owner. Owns tags/policies, approves policy changes.
#   No SELECT on encounters. Sees policy/tag metadata, not data.
# DHCS_AUDITOR — Reads AUDIT.ACCESS_DECISIONS only. No data access.

resource "snowflake_account_role" "state_program_analyst" {
  name    = "DHCS_STATE_PROGRAM_ANALYST"
  comment = "Persona: State program analyst. Statewide, program oversight, minimum-necessary PHI. Part 2 suppressed."
}

resource "snowflake_account_role" "county_analyst_la" {
  name    = "DHCS_COUNTY_ANALYST_LA"
  comment = "Persona: LA County behavioral health analyst. Los Angeles only (entitlements table), PHI masked, Part 2 suppressed."
}

resource "snowflake_account_role" "external_researcher" {
  name    = "DHCS_EXTERNAL_RESEARCHER"
  comment = "Persona: External research / oversight partner. De-identified aggregates only. Raw PHI request is denied."
}

resource "snowflake_account_role" "privacy_officer" {
  name    = "DHCS_PRIVACY_OFFICER"
  comment = "Persona: Privacy officer / data steward. Owns tags and policies. No SELECT on governed data."
}

resource "snowflake_account_role" "auditor" {
  name    = "DHCS_AUDITOR"
  comment = "Persona: Auditor. SELECT on AUDIT schema only. No data access."
}

# For demo/testing only: grant the persona roles to your own login
# so you can USE ROLE in Snowsight. Leave admin_user_name empty in
# production — users get roles via SCIM (see scim.tf), never manually.
resource "snowflake_grant_account_role" "demo_user_roles" {
  for_each = var.admin_user_name != "" ? toset(local.persona_roles) : toset([])

  role_name = each.value
  user_name = var.admin_user_name
}
