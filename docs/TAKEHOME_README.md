# DHCS Access Slice — README

## What I built, and what I faked

Built: Snowflake + Terraform slice of consumer onboarding/access for a synthetic behavioral health encounters dataset (12 rows, 3 counties). Tags (PHI/PII/Part 2/Non-sensitive) bound to central masking policies, a dynamic row access policy reading an entitlements table by CURRENT_ROLE(), secure views only (no direct table grants), a Snowflake Scripting REQUEST_ACCESS procedure that grants/denies without a ticket, and an append-only audit table with no PHI. Faked: identity (Snowflake roles stand in for IdP/SSO; SCIM integration exists but no live Entra/Okta tenant is wired up), ACCOUNTADMIN masking exemption for setup only, and Part 2 consent (SUD fields suppressed for all consumers instead of checked against a consent table).

## What I deliberately cut, and why

Cut: real IdP, cloud warehouse beyond one XS warehouse, UI, volume, tests, CI/CD, hash-chained audit, and CMS reporting. Each would eat the hour without proving the decision that matters — whether access is decided by policy-as-code or by a human/ticket. CMS reporting is a de-identified aggregate use-case, named but not built; it does not change the grant/deny logic. Tests were cut because the demo script (sql/03_demo.sql) is the test for this slice.

## Three decisions I would take to an architecture review

1. Tag-bound masking, not view-bound masking: one policy per type, changed once, applies everywhere. View-bound CASE statements drift across 58 counties.
2. Dynamic row policy, not hardcoded views: scope lives in ROLE_COUNTY_ENTITLEMENTS, read by CURRENT_ROLE(). Adding a county is an INSERT, not 58 view rewrites.
3. No direct table grants, only secure views: if a role can read the base table, masking and row policy can be bypassed. The absence of that grant is the control, not an oversight.

## What breaks first when this becomes multi-tenant and real

Classification drift. A new column arrives untagged, so no masking policy applies, and it leaks by default (fail-open). The fix is not more policy — it is a gate: no column ships without a tag, enforced in CI and in the provisioning procedure, plus a scheduled scan for untagged PHI-like columns.

## Pre-mortem: the likeliest reason this platform is unusable in year three

Exception sprawl. Every county and program gets a one-off masking exception or a custom view, the entitlements table becomes unreadable, and no one can say why a row was denied. The platform is not unusable because it is insecure — it is unusable because no one trusts its decisions. Prevention: policy-as-code in version control, audit reasons that name the policy version, and a quarterly exception review with an expiry on every exception.

## One thing I am probably wrong about

That statewide scope for the state program analyst is the right default. It may be too broad — minimum-necessary could mean program-scoped, not statewide, and a statewide grant that is rarely used is a standing privilege. I would test this in the review: if program oversight can be satisfied with program + county filters, the state role should be narrowed.
