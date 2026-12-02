# Consumer surface — secure views only. No direct table access.
# Anti-pattern rejected: hardcoded WHERE county = 'Los Angeles' in the view.
# These views have NO county filter. Filtering is done by RAP_COUNTY_SCOPE
# (dynamic, entitlements table) + masking policies (tag-bound).
# If you put the filter in the view, you need 58 views for 58 counties.

resource "snowflake_view" "vw_county_analyst" {
  database  = snowflake_database.cadhcs.name
  schema    = snowflake_schema.consumer.name
  name      = "VW_COUNTY_ANALYST_LA"
  is_secure = true
  comment   = "LA County analyst view. Row policy + masking apply automatically. No hardcoded county."

  depends_on = [snowflake_table.bh_encounters]

  statement = <<-EOF
    SELECT
      ENCOUNTER_ID,
      MEMBER_ID,
      MEMBER_NAME,
      DATE_OF_BIRTH,
      COUNTY,
      PROGRAM,
      DIAGNOSIS_CODE,
      SUD_FLAG,
      SERVICE_DATE,
      PROVIDER_NAME,
      COST_USD
    FROM "CADHCS-Homework"."CURATED"."BH_ENCOUNTERS"
  EOF
}

resource "snowflake_view" "vw_state_analyst" {
  database  = snowflake_database.cadhcs.name
  schema    = snowflake_schema.consumer.name
  name      = "VW_STATE_PROGRAM_ANALYST"
  is_secure = true
  comment   = "State program analyst view. Statewide via row policy (state role passes). PHI unmasked, Part 2 suppressed."

  depends_on = [snowflake_table.bh_encounters]

  statement = <<-EOF
    SELECT
      ENCOUNTER_ID,
      MEMBER_ID,
      MEMBER_NAME,
      DATE_OF_BIRTH,
      COUNTY,
      PROGRAM,
      DIAGNOSIS_CODE,
      SUD_FLAG,
      SERVICE_DATE,
      PROVIDER_NAME,
      COST_USD
    FROM "CADHCS-Homework"."CURATED"."BH_ENCOUNTERS"
  EOF
}

resource "snowflake_view" "vw_researcher_deidentified" {
  database  = snowflake_database.cadhcs.name
  schema    = snowflake_schema.consumer.name
  name      = "VW_EXTERNAL_RESEARCHER_DEIDENTIFIED"
  is_secure = true
  comment   = "External researcher view. Aggregates only, no row-level PHI/PII. This is the granted alternative to a denied raw-PHI request."

  depends_on = [snowflake_table.bh_encounters]

  statement = <<-EOF
    SELECT
      COUNTY,
      PROGRAM,
      DIAGNOSIS_CODE,
      COUNT(*) AS ENCOUNTER_COUNT,
      SUM(COST_USD) AS TOTAL_COST_USD
    FROM "CADHCS-Homework"."CURATED"."BH_ENCOUNTERS"
    GROUP BY COUNTY, PROGRAM, DIAGNOSIS_CODE
  EOF
}
