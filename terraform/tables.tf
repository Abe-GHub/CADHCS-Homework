# Data Foundation — tables (Segment 2)
# Synthetic data only. Seeded by sql/01_seed_data.sql after apply.
# Column tags are applied in sql/04_tag_policy_fallback.sql
# (ALTER TABLE ... SET TAG) to avoid provider preview resources.
# Masking then flows: column tag -> masking policy -> role.

resource "snowflake_table" "bh_encounters" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.curated.name
  name     = "BH_ENCOUNTERS"
  comment  = "Synthetic behavioral health encounters. 12 rows, 3 counties. No real PHI/PII."

  column {
    name = "ENCOUNTER_ID"
    type = "VARCHAR"
  }
  column {
    name = "MEMBER_ID"
    type = "VARCHAR"
  }
  column {
    name = "MEMBER_NAME"
    type = "VARCHAR"
  }
  column {
    name = "DATE_OF_BIRTH"
    type = "DATE"
  }
  column {
    name = "COUNTY"
    type = "VARCHAR"
  }
  column {
    name = "PROGRAM"
    type = "VARCHAR"
  }
  column {
    name = "DIAGNOSIS_CODE"
    type = "VARCHAR"
  }
  column {
    name = "SUD_FLAG"
    type = "VARCHAR"
  }
  column {
    name = "SERVICE_DATE"
    type = "DATE"
  }
  column {
    name = "PROVIDER_NAME"
    type = "VARCHAR"
  }
  column {
    name = "COST_USD"
    type = "NUMBER(10,2)"
  }
}

resource "snowflake_table" "role_county_entitlements" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.curated.name
  name     = "ROLE_COUNTY_ENTITLEMENTS"
  comment  = "Dynamic scope table for RAP_COUNTY_SCOPE. One row per role + county. Add a county = INSERT, not a new view."

  column {
    name = "ROLE_NAME"
    type = "VARCHAR"
  }
  column {
    name = "ALLOWED_COUNTY"
    type = "VARCHAR"
  }
  column {
    name = "PURPOSE"
    type = "VARCHAR"
  }
  column {
    name = "IS_ACTIVE"
    type = "BOOLEAN"
  }
}

resource "snowflake_table" "access_requests" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.curated.name
  name     = "ACCESS_REQUESTS"
  comment  = "Consumer access requests, before decision. Provisioning procedure reads this."

  column {
    name = "REQUEST_ID"
    type = "VARCHAR"
  }
  column {
    name = "CONSUMER_ROLE"
    type = "VARCHAR"
  }
  column {
    name = "DATASET"
    type = "VARCHAR"
  }
  column {
    name = "PURPOSE"
    type = "VARCHAR"
  }
  column {
    name = "REQUESTED_SCOPE"
    type = "VARCHAR"
  }
  column {
    name = "STATUS"
    type = "VARCHAR"
  }
  column {
    name = "CREATED_AT"
    type = "TIMESTAMP_NTZ"
  }
}

resource "snowflake_table" "access_decisions" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.audit.name
  name     = "ACCESS_DECISIONS"
  comment  = "Append-only audit. No PHI in any column — metadata, decision, reason, policy version, row count only."

  column {
    name = "DECISION_ID"
    type = "VARCHAR"
  }
  column {
    name = "REQUESTED_AT"
    type = "TIMESTAMP_NTZ"
  }
  column {
    name = "REQUESTER_ROLE"
    type = "VARCHAR"
  }
  column {
    name = "CONSUMER"
    type = "VARCHAR"
  }
  column {
    name = "DATASET"
    type = "VARCHAR"
  }
  column {
    name = "PURPOSE"
    type = "VARCHAR"
  }
  column {
    name = "DECISION"
    type = "VARCHAR"
  }
  column {
    name = "REASON"
    type = "VARCHAR"
  }
  column {
    name = "POLICY_VERSION"
    type = "VARCHAR"
  }
  column {
    name = "ROWS_RETURNED"
    type = "NUMBER"
  }
}
