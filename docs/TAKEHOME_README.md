# DHCS Access Slice — README

## What I built, and what I faked

Built: Snowflake **Standard Edition** slice of consumer onboarding/access for a synthetic behavioral health encounters dataset (12 rows, 3 counties). One governed secure view (`VW_BH_ENCOUNTERS_GOVERNED`) enforces masking with `CASE WHEN CURRENT_ROLE()` and row scope with an entitlements-table `WHERE`, plus per-persona secure views, a classification table (`GOVERNANCE.COLUMN_CLASSIFICATION`, the Standard substitute for TAG objects), a Snowflake Scripting `REQUEST_ACCESS` procedure that grants/denies without a ticket, and an append-only audit table with no PHI. Faked: identity (Snowflake roles stand in for IdP/SSO; SCIM integration exists but no live Entra/Okta tenant is wired up), ACCOUNTADMIN masking exemption for setup only, and Part 2 consent (SUD fields suppressed for all consumers instead of checked against a consent table). Masking policies, row access policies, and tag-based masking are **documented, not executed** — they need Enterprise Edition or higher, and the full policy version is enumerated in comments in the same cell as the secure view that implements it, and in `docs/ENTERPRISE_MASKING_STRATEGY.md`.

## What I deliberately cut, and why

Cut: real IdP, cloud warehouse beyond one XS warehouse, UI, volume, tests, CI/CD, hash-chained audit, and CMS reporting. Each would eat the hour without proving the decision that matters — whether access is decided by policy-as-code or by a human/ticket. CMS reporting is a de-identified aggregate use-case, named but not built; it does not change the grant/deny logic. Tests were cut because the demo script (sql/03_demo.sql) is the test for this slice. Enterprise masking/row policies were cut from execution because this account is Standard Edition — the secure-view route runs here, the policy route is documented in place.

## Three decisions I would take to an architecture review

1. One governed secure view, not one view per county: masking and scope live in one place, driven by `CURRENT_ROLE()` and the entitlements table. Adding a county is an INSERT, not 58 view rewrites. On Enterprise the same logic moves out of the view into masking + row access policies bound to tags — same decisions, engine-enforced.
2. Classification as a gate, not an afterthought: no column ships without a row in `COLUMN_CLASSIFICATION`. On Standard that table is the only thing stopping an untagged column from leaking; on Enterprise it becomes the TAG.
3. No direct table grants, only secure views: if a role can read the base table, view masking and scope can be bypassed. On Standard that grant absence is the control; on Enterprise a masking/row policy is a second control on the table. Production PHI also needs Business Critical (HIPAA/HITRUST), not just Enterprise.

## What breaks first when this becomes multi-tenant and real

View drift. On Standard, masking lives in the governed view's CASE statements, so a new column is protected only if the view is edited — and a second view copied for a new program will drift from the first. The fix is not more views — it is the Enterprise migration (tag-bound policies, one change applies everywhere) plus a gate: no column ships without a classification row, enforced in CI and in the provisioning procedure, plus a scheduled scan for unclassified PHI-like columns.

## Pre-mortem: the likeliest reason this platform is unusable in year three

Exception sprawl. Every county and program gets a one-off masking exception or a custom view, the entitlements table becomes unreadable, and no one can say why a row was denied. The platform is not unusable because it is insecure — it is unusable because no one trusts its decisions. Prevention: policy-as-code in version control, audit reasons that name the policy version, and a quarterly exception review with an expiry on every exception.

## One thing I am probably wrong about

That statewide scope for the state program analyst is the right default. It may be too broad — minimum-necessary could mean program-scoped, not statewide, and a statewide grant that is rarely used is a standing privilege. I would test this in the review: if program oversight can be satisfied with program + county filters, the state role should be narrowed.
