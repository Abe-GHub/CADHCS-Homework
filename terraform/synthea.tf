# Synthea staging — Terraform
# Source: MITRE Synthea, synthetic, CSV export.
# See docs/SYNTHEA_MAPPING.md for the full file -> table map.
# Staging tables hold only the columns the homework needs.
# Full Synthea dictionary: https://github.com/synthetichealth/synthea/wiki/CSV-File-Data-Dictionary

resource "snowflake_schema" "raw" {
  database = snowflake_database.cadhcs.name
  name     = "RAW"
  comment  = "Synthea staging. Raw CSV as landed. No consumer role queries RAW directly."
}

# --- 1. Member ---
resource "snowflake_table" "synthea_patients" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.raw.name
  name     = "SYNTHEA_PATIENTS"
  comment  = "Synthea patients.csv. Synthetic. SSN column is staged to demonstrate PII masking — it is synthetic, never real."

  column { name = "ID"; type = "VARCHAR" }
  column { name = "BIRTHDATE"; type = "DATE" }
  column { name = "SSN"; type = "VARCHAR" }
  column { name = "FIRST"; type = "VARCHAR" }
  column { name = "LAST"; type = "VARCHAR" }
  column { name = "GENDER"; type = "VARCHAR" }
  column { name = "RACE"; type = "VARCHAR" }
  column { name = "ETHNICITY"; type = "VARCHAR" }
  column { name = "CITY"; type = "VARCHAR" }
  column { name = "STATE"; type = "VARCHAR" }
  column { name = "COUNTY"; type = "VARCHAR" }
  column { name = "FIPS"; type = "VARCHAR" }
  column { name = "ZIP"; type = "VARCHAR" }
}

# --- 2. Claims ---
resource "snowflake_table" "synthea_claims" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.raw.name
  name     = "SYNTHEA_CLAIMS"
  comment  = "Synthea claims.csv. Diagnosis1-8 are SNOMED-CT in the CSV — ICD-10 comes from CURATED.ICD10_MAP."

  column { name = "ID"; type = "VARCHAR" }
  column { name = "PATIENT_ID"; type = "VARCHAR" }
  column { name = "PROVIDER_ID"; type = "VARCHAR" }
  column { name = "PAYER_ID"; type = "VARCHAR" }
  column { name = "DIAGNOSIS1"; type = "VARCHAR" }
  column { name = "DIAGNOSIS2"; type = "VARCHAR" }
  column { name = "SERVICE_DATE"; type = "TIMESTAMP_NTZ" }
  column { name = "STATUS1"; type = "VARCHAR" }
  column { name = "OUTSTANDING1"; type = "NUMBER(12,2)" }
  column { name = "CLAIM_TYPE_ID1"; type = "NUMBER" }
}

resource "snowflake_table" "synthea_claim_txns" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.raw.name
  name     = "SYNTHEA_CLAIM_TXNS"
  comment  = "Synthea claims_transactions.csv. Line items per claim."

  column { name = "ID"; type = "VARCHAR" }
  column { name = "CLAIM_ID"; type = "VARCHAR" }
  column { name = "PATIENT_ID"; type = "VARCHAR" }
  column { name = "TXN_TYPE"; type = "VARCHAR" }
  column { name = "AMOUNT"; type = "NUMBER(12,2)" }
  column { name = "PROCEDURE_CODE"; type = "VARCHAR" }
  column { name = "DIAGNOSIS_REF1"; type = "NUMBER" }
  column { name = "UNITS"; type = "NUMBER" }
}

# --- 3. Eligibility ---
resource "snowflake_table" "synthea_payer_transitions" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.raw.name
  name     = "SYNTHEA_PAYER_TRANSITIONS"
  comment  = "Synthea payer_transitions.csv. Eligibility / coverage periods."

  column { name = "PATIENT_ID"; type = "VARCHAR" }
  column { name = "MEMBER_ID"; type = "VARCHAR" }
  column { name = "START_YEAR"; type = "NUMBER" }
  column { name = "END_YEAR"; type = "NUMBER" }
  column { name = "PAYER_ID"; type = "VARCHAR" }
  column { name = "OWNERSHIP"; type = "VARCHAR" }
}

resource "snowflake_table" "synthea_payers" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.raw.name
  name     = "SYNTHEA_PAYERS"
  comment  = "Synthea payers.csv. Unique_Customers / Member_Months are the membership-count source."

  column { name = "ID"; type = "VARCHAR" }
  column { name = "NAME"; type = "VARCHAR" }
  column { name = "OWNERSHIP"; type = "VARCHAR" }
  column { name = "UNIQUE_CUSTOMERS"; type = "NUMBER" }
  column { name = "MEMBER_MONTHS"; type = "NUMBER" }
}

# --- 4. Clinical ---
resource "snowflake_table" "synthea_conditions" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.raw.name
  name     = "SYNTHEA_CONDITIONS"
  comment  = "Synthea conditions.csv. Code is SNOMED-CT, Description is the human label used for ICD-10 mapping."

  column { name = "PATIENT_ID"; type = "VARCHAR" }
  column { name = "ENCOUNTER_ID"; type = "VARCHAR" }
  column { name = "START_DATE"; type = "DATE" }
  column { name = "STOP_DATE"; type = "DATE" }
  column { name = "CODE_SYSTEM"; type = "VARCHAR" }
  column { name = "CODE"; type = "VARCHAR" }
  column { name = "DESCRIPTION"; type = "VARCHAR" }
}

resource "snowflake_table" "synthea_encounters" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.raw.name
  name     = "SYNTHEA_ENCOUNTERS"
  comment  = "Synthea encounters.csv."

  column { name = "ID"; type = "VARCHAR" }
  column { name = "PATIENT_ID"; type = "VARCHAR" }
  column { name = "START_TS"; type = "TIMESTAMP_NTZ" }
  column { name = "ENCOUNTER_CLASS"; type = "VARCHAR" }
  column { name = "CODE"; type = "VARCHAR" }
  column { name = "DESCRIPTION"; type = "VARCHAR" }
  column { name = "TOTAL_CLAIM_COST"; type = "NUMBER(12,2)" }
  column { name = "PAYER_COVERAGE"; type = "NUMBER(12,2)" }
  column { name = "REASON_CODE"; type = "VARCHAR" }
  column { name = "REASON_DESCRIPTION"; type = "VARCHAR" }
}

# --- ICD-10 mapping (description keyword -> ICD-10) ---
resource "snowflake_table" "icd10_map" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.curated.name
  name     = "ICD10_MAP"
  comment  = "Description keyword -> ICD-10. Manual review. Unmapped descriptions fail closed (NULL, NEEDS_REVIEW). See sql/06 for seed rows."

  column { name = "DESCRIPTION_KEYWORD"; type = "VARCHAR" }
  column { name = "ICD10_CODE"; type = "VARCHAR" }
  column { name = "ICD10_DESCRIPTION"; type = "VARCHAR" }
  column { name = "IS_PART2"; type = "BOOLEAN" }
}

# --- Curated mart built from Synthea (created as a table by SQL, not Terraform) ---
# BH_ENCOUNTERS_SYNTH is created in sql/06_synthea_curated_and_reporting.sql
# as CREATE OR REPLACE TABLE ... AS SELECT ... so it can be rebuilt after
# each Synthea load without a Terraform apply. Tags + row policy are
# attached in that same SQL file.
