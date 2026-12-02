# 4. Tags for Non-PHI/PII and PHI/PII
# 5. Connect tags to policies (tag.masking_policies) — then policies
#    connect to roles via CURRENT_ROLE() in the policy body (policies.tf).
#
# Design: one tag per classification. The tag's presence triggers its policy.
# This is why we do NOT use a single CLASSIFICATION tag with multiple values —
# one tag = one policy per data type, no ambiguity about which policy applies.
#
# If your provider version rejects masking_policies on snowflake_tag,
# use sql/04_tag_policy_fallback.sql:
#   ALTER TAG "CADHCS-Homework".GOVERNANCE.PHI SET MASKING POLICY ...;

resource "snowflake_tag" "phi" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.governance.name
  name     = "PHI"
  allowed_values = ["YES"]
  comment  = "Protected Health Information (HIPAA). Masked unless role is in phi_unmasked_roles."

  masking_policies = [
    snowflake_masking_policy.mask_phi_varchar.fully_qualified_name,
    snowflake_masking_policy.mask_phi_date.fully_qualified_name,
  ]
}

resource "snowflake_tag" "pii" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.governance.name
  name     = "PII"
  allowed_values = ["YES"]
  comment  = "Personally Identifiable Information. Partially masked for county, fully masked for external."

  masking_policies = [
    snowflake_masking_policy.mask_pii_varchar.fully_qualified_name,
  ]
}

resource "snowflake_tag" "part2" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.governance.name
  name     = "PART2"
  allowed_values = ["YES"]
  comment  = "42 CFR Part 2 — substance-use-disorder records. Stricter than HIPAA. Suppressed for all consumer roles in this slice; real system checks consent, not role alone."

  masking_policies = [
    snowflake_masking_policy.mask_part2_varchar.fully_qualified_name,
  ]
}

resource "snowflake_tag" "non_sensitive" {
  database = snowflake_database.cadhcs.name
  schema   = snowflake_schema.governance.name
  name     = "NON_SENSITIVE"
  allowed_values = ["YES"]
  comment  = "Non-PHI / non-PII. Internal / operational fields. No masking policy — deliberately unmasked, so the absence of a policy is visible."
}
