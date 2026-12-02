# 1. Database: CADHCS-Homework
# 2. Warehouse + schemas for the access slice

resource "snowflake_warehouse" "dhcs_homework_wh" {
  name                = "DHCS_HOMEWORK_WH"
  warehouse_size      = "XSMALL"
  auto_suspend        = 60
  auto_resume         = true
  initially_suspended = true
  comment             = "CA-DHCS Homework. XS, auto-suspend 60s. Start it before the interview demo."
}

resource "snowflake_database" "cadhcs" {
  name    = var.database_name
  comment = "CA DHCS Homework — Enterprise Data Platform Access Slice. Synthetic data only. No real PHI/PII."
}

resource "snowflake_schema" "governance" {
  database = snowflake_database.cadhcs.name
  name     = "GOVERNANCE"
  comment  = "Tags, masking policies, row access policies. Owned by DHCS_PRIVACY_OFFICER."
}

resource "snowflake_schema" "curated" {
  database = snowflake_database.cadhcs.name
  name     = "CURATED"
  comment  = "Governed tables only. No consumer role gets direct SELECT here — only secure views in CONSUMER."
}

resource "snowflake_schema" "consumer" {
  database = snowflake_database.cadhcs.name
  name     = "CONSUMER"
  comment  = "Secure views provisioned per consumer. This is the only data surface consumers query."
}

resource "snowflake_schema" "audit" {
  database = snowflake_database.cadhcs.name
  name     = "AUDIT"
  comment  = "Append-only access decisions. No PHI in audit rows — metadata, counts, and policy version only."
}
