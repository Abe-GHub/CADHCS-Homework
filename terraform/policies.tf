# 3. Policies for Non-PHI/PII and PHI/PII
#
# Anti-pattern (rejected): hardcoded masking in each view, e.g.
#   SELECT CASE WHEN ... THEN name ELSE '***' END — copied per view, drifts.
# Pattern (used): ONE central masking policy per type, bound to a tag.
#   Change the policy once, every tagged column follows. Tag -> policy -> role.
#
# Anti-pattern (rejected): hardcoded WHERE county = 'Los Angeles' in views.
# Pattern (used): ONE row access policy that reads ROLE_COUNTY_ENTITLEMENTS
#   by CURRENT_ROLE(). Add a county = INSERT one row, not rewrite 58 views.
#   See sql/04_tag_policy_fallback.sql for the ALTER TABLE ... ADD ROW ACCESS POLICY
#   step — Terraform creates the policy; SQL attaches it, to avoid
#   provider preview resources for policy application.

resource "snowflake_masking_policy" "mask_phi_varchar" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.governance.name
  name     = "MASK_PHI_VARCHAR"
  comment  = "PHI (VARCHAR): unmasked only for DHCS_STATE_PROGRAM_ANALYST (+ ACCOUNTADMIN for homework setup). All other roles see ***MASKED***."

  argument {
    name = "val"
    type = "VARCHAR"
  }

  body = <<-EOF
    CASE
      WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN val
      ELSE '***MASKED***'
    END
  EOF

  return_data_type = "VARCHAR"
}

resource "snowflake_masking_policy" "mask_phi_date" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.governance.name
  name     = "MASK_PHI_DATE"
  comment  = "PHI (DATE, e.g. DOB): state sees full date, county sees year only, others see NULL. Minimum-necessary by role."

  argument {
    name = "val"
    type = "DATE"
  }

  body = <<-EOF
    CASE
      WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN val
      WHEN CURRENT_ROLE() = 'DHCS_COUNTY_ANALYST_LA' THEN DATE_TRUNC('YEAR', val)
      ELSE NULL
    END
  EOF

  return_data_type = "DATE"
}

resource "snowflake_masking_policy" "mask_pii_varchar" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.governance.name
  name     = "MASK_PII_VARCHAR"
  comment  = "PII (VARCHAR): state sees full, county sees first character + ***, external sees ***MASKED***."

  argument {
    name = "val"
    type = "VARCHAR"
  }

  body = <<-EOF
    CASE
      WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN val
      WHEN CURRENT_ROLE() = 'DHCS_COUNTY_ANALYST_LA' THEN LEFT(val, 1) || '***'
      ELSE '***MASKED***'
    END
  EOF

  return_data_type = "VARCHAR"
}

resource "snowflake_masking_policy" "mask_part2_varchar" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.governance.name
  name     = "MASK_PART2_VARCHAR"
  comment  = "42 CFR Part 2 (VARCHAR): suppressed for ALL consumer roles in this slice. Real system must check consent, not role alone — that check is deliberately cut, see README."

  argument {
    name = "val"
    type = "VARCHAR"
  }

  body = <<-EOF
    CASE
      WHEN CURRENT_ROLE() = 'ACCOUNTADMIN' THEN val
      ELSE NULL
    END
  EOF

  return_data_type = "VARCHAR"
}

# Row access policy — dynamic, not hardcoded.
# Signature is the COUNTY column from BH_ENCOUNTERS.
# Body: statewide roles pass; others pass only if an ACTIVE row exists
# in CURATED.ROLE_COUNTY_ENTITLEMENTS for CURRENT_ROLE() + that county.
resource "snowflake_row_access_policy" "rap_county_scope" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.governance.name
  name     = "RAP_COUNTY_SCOPE"
  comment  = "Row access: dynamic by CURRENT_ROLE() + entitlements table. No hardcoded county in any view."

  depends_on = [snowflake_table.role_county_entitlements]

  argument {
    name = "county_arg"
    type = "VARCHAR"
  }

  body = <<-EOF
    CASE
      WHEN CURRENT_ROLE() IN ('DHCS_STATE_PROGRAM_ANALYST', 'ACCOUNTADMIN') THEN TRUE
      WHEN EXISTS (
        SELECT 1
        FROM "CADHCS-Homework"."CURATED"."ROLE_COUNTY_ENTITLEMENTS" e
        WHERE e.ROLE_NAME = CURRENT_ROLE()
          AND e.ALLOWED_COUNTY = county_arg
          AND e.IS_ACTIVE = TRUE
      ) THEN TRUE
      ELSE FALSE
    END
  EOF
}
