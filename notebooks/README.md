# Snowsight Notebooks — Split (Simple Route)

Primary build/demo path. Terraform in `../terraform/` is an appendix.

GitHub: https://github.com/Abe-Ghub/CADHCS-Homework

## The split — 4 notebooks, run in order

| # | Notebook | What it does | Run as |
|---|---|---|---|
| 1 | `01_Environment_Setup.sql` | Warehouse `DHCS_HOMEWORK_WH`, database `"CADHCS-Homework"`, schemas `GOVERNANCE` / `CURATED` / `CONSUMER` / `AUDIT` / `RAW`, 5 persona roles | ACCOUNTADMIN |
| 2 | `02_Schema_Creation.sql` | Tables, tags (PHI/PII/PART2/NON_SENSITIVE), masking policies, row access policy, secure views. No data, no grants yet | ACCOUNTADMIN |
| 3 | `03_Data_Loading.sql` | Seed entitlements + 12-row encounters + ICD-10 map. Synthea load (optional) + curated Synthea mart. Reporting views: membership, claim volume, ICD counts | ACCOUNTADMIN |
| 4 | `04_User_Provisioning_Security.sql` | Grants, SCIM integration, `REQUEST_ACCESS` procedure, demo UC1 granted / UC2 denied / UC3 denied, audit tail, live change | ACCOUNTADMIN (demo queries switch roles) |

`DHCS_Access_Slice.sql` in this folder is the same content as one
all-in-one file, for a Worksheet Run All. The 4 split files above are
the notebook version — one notebook per topic, for the demo story.

## Create the notebooks in Snowsight (5 minutes each, or all at once)

1. Reactivate Snowflake, log into Snowsight.
2. Projects → Notebooks → + Notebook. Name it `01_Environment_Setup`, etc.
   Warehouse: `DHCS_HOMEWORK_WH` (created in Notebook 01).
3. Copy one split file into one notebook, one `--` section per SQL cell.
4. Run top to bottom, in order 01 → 02 → 03 → 04.
   Do not skip — 02 needs the database/schemas from 01, 03 needs the
   tables/policies from 02, 04 needs the views/data from 02/03.

## Demo (10 minutes, Notebook 04)

- UC1 granted: county, LA only, masked, SUD NULL. 4 rows.
- UC2 denied: researcher, statewide unmasked PHI. Aggregates only.
- UC3 denied: same county analyst, Fresno. No entitlement.
- Audit tail: 3 decisions, reasons, policy version, no PHI.

## Live change (12 minutes, Notebook 04, bottom)

1. Add a county: one `INSERT` into `ROLE_COUNTY_ENTITLEMENTS`,
   re-run UC3 — now granted, Fresno appears. No view rewrite.
2. Tighten masking: edit `MASK_PHI_VARCHAR`, re-run the county view.
