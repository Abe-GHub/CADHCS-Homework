# Grants — least privilege, and the key denial:
# NO consumer role gets SELECT on CURATED.BH_ENCOUNTERS.
# They get SELECT only on their secure view in CONSUMER.
# If a role could read the base table, masking + row policy could be bypassed
# by querying the table directly — so that grant is deliberately absent.

# --- Warehouse + database USAGE for all persona roles ---

resource "snowflake_grant_privileges_to_account_role" "warehouse_usage" {
  for_each = toset(local.persona_roles)

  privileges        = ["USAGE"]
  account_role_name = each.value
  on_account_object {
    object_type = "WAREHOUSE"
    object_name = snowflake_warehouse.dhcs_homework_wh.name
  }
}

resource "snowflake_grant_privileges_to_account_role" "database_usage" {
  for_each = toset(local.persona_roles)

  privileges        = ["USAGE"]
  account_role_name = each.value
  on_account_object {
    object_type = "DATABASE"
    object_name = snowflake_database.cadhcs.name
  }
}

# --- Schema USAGE ---

resource "snowflake_grant_privileges_to_account_role" "consumer_schema_usage" {
  for_each = toset([
    "DHCS_STATE_PROGRAM_ANALYST",
    "DHCS_COUNTY_ANALYST_LA",
    "DHCS_EXTERNAL_RESEARCHER",
  ])

  privileges        = ["USAGE"]
  account_role_name = each.value
  on_schema {
    schema_name = snowflake_schema.consumer.fully_qualified_name
  }
}

resource "snowflake_grant_privileges_to_account_role" "audit_schema_usage" {
  for_each = toset([
    "DHCS_AUDITOR",
    "DHCS_PRIVACY_OFFICER",
  ])

  privileges        = ["USAGE"]
  account_role_name = each.value
  on_schema {
    schema_name = snowflake_schema.audit.fully_qualified_name
  }
}

resource "snowflake_grant_privileges_to_account_role" "governance_schema_usage" {
  privileges        = ["USAGE"]
  account_role_name = "DHCS_PRIVACY_OFFICER"
  on_schema {
    schema_name = snowflake_schema.governance.fully_qualified_name
  }
}

# --- View SELECT ---

resource "snowflake_grant_privileges_to_account_role" "view_county_select" {
  privileges        = ["SELECT"]
  account_role_name = "DHCS_COUNTY_ANALYST_LA"
  on_schema_object {
    object_type = "VIEW"
    object_name = snowflake_view.vw_county_analyst.fully_qualified_name
  }
}

resource "snowflake_grant_privileges_to_account_role" "view_state_select" {
  privileges        = ["SELECT"]
  account_role_name = "DHCS_STATE_PROGRAM_ANALYST"
  on_schema_object {
    object_type = "VIEW"
    object_name = snowflake_view.vw_state_analyst.fully_qualified_name
  }
}

resource "snowflake_grant_privileges_to_account_role" "view_researcher_select" {
  privileges        = ["SELECT"]
  account_role_name = "DHCS_EXTERNAL_RESEARCHER"
  on_schema_object {
    object_type = "VIEW"
    object_name = snowflake_view.vw_researcher_deidentified.fully_qualified_name
  }
}

# --- Audit SELECT for auditor ---

resource "snowflake_grant_privileges_to_account_role" "audit_table_select" {
  privileges        = ["SELECT"]
  account_role_name = "DHCS_AUDITOR"
  on_schema_object {
    object_type = "TABLE"
    object_name = snowflake_table.access_decisions.fully_qualified_name
  }
}
