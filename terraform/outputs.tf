output "database_name" {
  value       = snowflake_database.cadhcs.name
  description = "Database created: CADHCS-Homework (quoted identifier)."
}

output "warehouse_name" {
  value       = snowflake_warehouse.dhcs_homework_wh.name
  description = "Warehouse: DHCS_HOMEWORK_WH (XS, auto-suspend 60s)."
}

output "persona_roles" {
  value       = local.persona_roles
  description = "Persona roles created."
}

output "scim_integration_name" {
  value       = snowflake_scim_integration.dhcs_scim.name
  description = "SCIM security integration name. Use it for SYSTEM$GENERATE_SCIM_ACCESS_TOKEN(...)."
}

output "scim_client" {
  value       = var.scim_client
  description = "SCIM client configured (AZURE / OKTA / GENERIC)."
}

output "scim_run_as_role" {
  value       = local.scim_run_as_role
  description = "Provisioner role for SCIM (AAD_PROVISIONER / OKTA_PROVISIONER / GENERIC_SCIM_PROVISIONER)."
}

output "next_steps" {
  value       = <<-EOF
    1. Run sql/01_seed_data.sql in Snowsight (ACCOUNTADMIN).
    2. Run sql/04_tag_policy_fallback.sql — tags columns + attaches row access policy.
    3. Run sql/02_provisioning.sql — creates REQUEST_ACCESS procedure.
    4. Run sql/03_demo.sql — granted (county) + denied (researcher) demo.
    5. SCIM: SELECT SYSTEM$GENERATE_SCIM_ACCESS_TOKEN('${snowflake_scim_integration.dhcs_scim.name}');
       See docs/SCIM_MAPPING.md for the Entra ID / Okta steps.
  EOF
  description = "Next steps after terraform apply."
}
