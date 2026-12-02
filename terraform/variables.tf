variable "snowflake_account" {
  type        = string
  description = "Snowflake account identifier, e.g. xy12345.us-east-1 or <org>-<account>. Find it in Snowsight: SELECT CURRENT_ACCOUNT(), CURRENT_ORGANIZATION_NAME();"
}

variable "snowflake_user" {
  type        = string
  description = "Snowflake login user for Terraform. Must be able to use ACCOUNTADMIN for this homework slice."
}

variable "snowflake_role" {
  type        = string
  default     = "ACCOUNTADMIN"
  description = "Role Terraform runs as. ACCOUNTADMIN is required to create roles, tags, masking/row-access policies, and SCIM integrations."
}

variable "snowflake_warehouse" {
  type        = string
  default     = "DHCS_HOMEWORK_WH"
  description = "Warehouse Terraform uses. Created by main.tf if it does not exist."
}

variable "snowflake_password" {
  type        = string
  sensitive   = true
  default     = null
  description = "Password auth. Prefer SNOWFLAKE_PASSWORD env var. Leave null if using key-pair auth."
}

variable "snowflake_private_key_path" {
  type        = string
  default     = null
  description = "Path to RSA private key (.p8) for key-pair auth. Leave null if using password auth."
}

variable "snowflake_authenticator" {
  type        = string
  default     = "SNOWFLAKE"
  description = "SNOWFLAKE for password/key-pair. Use SNOWFLAKE_JWT for key-pair JWT, if your account requires it."
}

variable "database_name" {
  type        = string
  default     = "CADHCS-Homework"
  description = "Database name as requested. Note: the hyphen means Snowflake stores it as a quoted identifier \"CADHCS-Homework\". All SQL in sql/ uses quoted identifiers."
}

variable "admin_user_name" {
  type        = string
  default     = ""
  description = "Your Snowflake username (e.g. ABRAHAM) to grant the demo persona roles to for testing with USE ROLE. Leave empty to skip."
}

variable "scim_client" {
  type        = string
  default     = "AZURE"
  description = "IdP SCIM client: AZURE (Entra ID), OKTA, or GENERIC."

  validation {
    condition     = contains(["AZURE", "OKTA", "GENERIC"], var.scim_client)
    error_message = "scim_client must be AZURE, OKTA, or GENERIC."
  }
}
