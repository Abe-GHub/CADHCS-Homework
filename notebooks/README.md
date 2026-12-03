# Snowsight Notebooks — Single Notebook (Simple Route)

Primary build/demo path. Terraform in `../terraform/` is an appendix.

GitHub: https://github.com/Abe-Ghub/CADHCS-Homework

## The single notebook — pull into Snowsight

**`DHCS_Access_Slice.ipynb`** — one notebook, 145 cells, in the right sequence:
20 Markdown + 125 SQL cells, one SQL statement per cell.

1. Environment Setup — warehouse, database, schemas, 5 persona roles
2. Schema Creation — tables, classification table, governed secure view, per-persona views
3. Data Loading — seed 12 rows + ICD-10 map, Synthea (optional), reporting views
4. User Provisioning, Setup, Security — grants, SCIM, `REQUEST_ACCESS`,
   demo UC1 granted / UC2 denied / UC3 denied, audit tail, live change

**Standard Edition:** masking policies, row access policies, and TAGs need
Enterprise+, so they are NOT executed here. Masking is enforced in the
governed secure view `VW_BH_ENCOUNTERS_GOVERNED` (**sql_037**), and the
masking-policy equivalent is enumerated in `--` comments in that SAME cell.
Full strategy: `../docs/ENTERPRISE_MASKING_STRATEGY.md`.

Built from the 4 split files (`01`–`04`) by `../build_notebook.py` —
re-run that script after editing any split file to regenerate the `.ipynb`.

## Import into Snowsight

1. Download `DHCS_Access_Slice.ipynb` from GitHub — open the file on GitHub,
   click **Download raw file** (do not right-click / save the HTML page).
2. Snowsight → **Projects → Notebooks** → **Import from .ipynb** (top right).
3. Select the downloaded file. In the Create Notebook dialog, pick
   database `"CADHCS-Homework"`, a schema (e.g. `CURATED`), and warehouse
   `DHCS_HOMEWORK_WH` (the notebook creates it in Section 1 if missing),
   then **Create**.
4. **Run All**, top to bottom. Do not skip sections — 02 needs 01,
   03 needs 02, 04 needs 02/03.

The 4 split `.sql` files (`01_Environment_Setup.sql` … 
`04_User_Provisioning_Security.sql`) are the same content, one file per
section, for pasting cell-by-cell if you prefer that over import.
`DHCS_Access_Slice.sql` is the same content as one all-in-one SQL file,
for a Worksheet Run All.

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
