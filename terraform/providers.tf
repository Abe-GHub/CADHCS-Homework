# CA-DHCS Homework — Snowflake Terraform
# Provider: Snowflake-Labs/snowflake v1.x
# Docs checked Dec 2, 2026:
# - v1 uses snowflake_account_role (not snowflake_role)
# - grants use snowflake_grant_privileges_to_account_role
# - masking policy: argument { name, type } + body + return_data_type
# - row access policy: argument { name, type } + body
# - SCIM: snowflake_scim_integration, scim_client = AZURE | OKTA | GENERIC,
#   run_as_role = AAD_PROVISIONER | OKTA_PROVISIONER | GENERIC_SCIM_PROVISIONER
# - tag -> masking policy: snowflake_tag.masking_policies (v1).
#   snowflake_tag_masking_policy_association was deprecated in 0.99.0.
#   If your provider version rejects masking_policies on the tag,
#   use sql/04_tag_policy_fallback.sql instead (ALTER TAG ... SET MASKING POLICY).

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    snowflake = {
      source  = "Snowflake-Labs/snowflake"
      version = "~> 1.0"
    }
  }
}

provider "snowflake" {
  account     = var.snowflake_account
  user        = var.snowflake_user
  role        = var.snowflake_role
  warehouse   = var.snowflake_warehouse
  authenticator = var.snowflake_authenticator

  # Auth: prefer env vars. Do NOT commit secrets.
  #   SNOWFLAKE_PASSWORD, or SNOWFLAKE_PRIVATE_KEY_PATH
  # These two variables are null by default; set one of them
  # via terraform.tfvars (gitignored) or env var TF_VAR_snowflake_password.
  password         = var.snowflake_password
  private_key_path = var.snowflake_private_key_path
}
