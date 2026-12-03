# CA-DHCS Homework — Enterprise Data Platform Access Slice

Snowflake + Terraform. Thin working slice of the consumer onboarding and
access path for a PHI dataset. No human in the loop, no Python.

**Simple route (primary): Snowsight Notebook — Standard Edition, secure views — see `notebooks/README.md`.**
Single notebook to import into Snowsight: `notebooks/DHCS_Access_Slice.ipynb`
(139 cells: 17 Markdown + 122 SQL, 01→02→03→04 in order, setup only — demo is separate, below).
Test identities in Notebook 04: `DHCS_TEST_USER` (PERSON, interactive) and
`DHCS_DEMO_SVC` (SERVICE service principal, key pair / Entra OAuth) — see
`docs/TEST_USER_AND_SERVICE_PRINCIPAL.md`.

**Demo (separate notebook): `notebooks/DEMO_CADHCS.ipynb`** (19 cells: 6 Markdown + 13 SQL, source `notebooks/DEMO_CADHCS.sql`, also built by `build_notebook.py`).
Run `DHCS_Access_Slice.ipynb` first as ACCOUNTADMIN, then open `DEMO_CADHCS.ipynb` as `DHCS_TEST_USER` in a private/incognito Snowsight window and run it top to bottom — verification cell, UC1 GRANTED, UC2 DENIED, UC3 DENIED, audit tail. No ACCOUNTADMIN in the demo notebook. No password, key, secret, or
Entra Application ID is in the repo; those are set by you, outside GitHub.
Masking policies / row access policies / TAGs need Enterprise+, so masking is
enforced in the governed secure view, with the masking-policy version
enumerated in `--` comments in the SAME cell as that view
(`sql_038`, `VW_BH_ENCOUNTERS_GOVERNED`). Full strategy:
`docs/ENTERPRISE_MASKING_STRATEGY.md`.
Split sources are `notebooks/01_Environment_Setup.sql` →
`02_Schema_Creation.sql` → `03_Data_Loading.sql` →
`04_User_Provisioning_Security.sql`; re-run `build_notebook.py` after
editing a split file to regenerate the `.ipynb`.
Terraform in `terraform/` is Enterprise-only — it will fail on Standard —
kept as an appendix for the architecture conversation, not the demo path.

GitHub: https://github.com/Abe-Ghub/CADHCS-Homework

Take-home brief: `Data_Leader_-_Take-Home___Platform_Access_Slice.docx`
(1 hour, solo, AI tools expected, demo + live change in the review).
The one-page take-home README with the six required headings is
`docs/TAKEHOME_README.md` — this file is the repo / execution README.

## Diagrams — draw.io (3 pages)

`diagrams/DHCS_Access_Slice.drawio` — open at app.diagrams.net (File → Open).
Page 1 Reference Architecture (Snowflake Standard Edition, secure-view enforcement),
page 2 Data Flow / supply chain (Synthea → RAW → CURATED mart → governed views),
page 3 User Experience Flow (REQUEST_ACCESS → granted / denied → audit).

## Data source — Synthea (chosen for the slice)

MITRE Synthea, synthetic, 100 California patients, seed 12345.
See `docs/SYNTHEA_MAPPING.md` for the full map.

- Member → `patients.csv`, Claims → `claims.csv` + `claims_transactions.csv`,
  Eligibility → `payers.csv` + `payer_transitions.csv`,
  Clinical → `conditions.csv` + `encounters.csv`
- ICD codes: Synthea CSV codes are SNOMED-CT, not ICD-10. ICD-10 comes
  from `CURATED.ICD10_MAP` (description keyword → ICD-10, Part 2 flag).
  Unmapped descriptions fail closed (`NEEDS_REVIEW`).
- Reporting, no finance: membership counts, claim volume, ICD counts —
  `CONSUMER.VW_MEMBERSHIP_COUNTS`, `VW_CLAIM_VOLUME`, `VW_ICD_COUNTS`.

Run order with Synthea:
```bash
# generate (laptop, JDK 17+):
./run_synthea -p 100 -s 12345 California --exporter.csv.export=true
# terraform apply, then in Snowsight:
#   sql/05_synthea_generate_and_load.sql
#   sql/06_synthea_curated_and_reporting.sql
#   sql/03_demo.sql  (swap view names to the Synthea mart if needed)
```
The 12-row seed in `sql/01_seed_data.sql` remains as the fallback if
Synthea is not loaded — same policies, same three use-cases.

## What this builds

| Segment | What |
|---|---|
| 1. Persona | 5 roles: State Program Analyst, LA County Analyst, External Researcher, Privacy Officer, Auditor. No role inheritance across personas. |
| 2. Data Foundation | Database `"CADHCS-Homework"`, warehouse `DHCS_HOMEWORK_WH` (XS, auto-suspend 60s), schemas `GOVERNANCE` / `CURATED` / `CONSUMER` / `AUDIT`. Synthetic `BH_ENCOUNTERS` (12 rows, 3 counties), `ROLE_COUNTY_ENTITLEMENTS`, `ACCESS_REQUESTS`, `ACCESS_DECISIONS` (append-only, no PHI). |
| 3. Use-Cases | UC1 granted (county, LA, masked), UC2 denied (external researcher, statewide unmasked PHI), UC3 denied (county asking for Fresno). See `sql/03_demo.sql`. |
| 4. Anti-pattern → pattern | Hardcoded `WHERE county='Los Angeles'` in views → dynamic row access policy reading the entitlements table by `CURRENT_ROLE()`. Hardcoded masking `CASE` in views → central masking policy bound to a tag. Per-consumer table copies → single governed table + secure views. PHI in audit → metadata only. |

Chain: **Tag → Masking Policy → Role**
- Tag `GOVERNANCE.PHI` → policy `MASK_PHI_VARCHAR` / `MASK_PHI_DATE`
- Tag `GOVERNANCE.PII` → policy `MASK_PII_VARCHAR`
- Tag `GOVERNANCE.PART2` → policy `MASK_PART2_VARCHAR` (suppressed for all consumers)
- Tag `GOVERNANCE.NON_SENSITIVE` → no policy, deliberately unmasked
- Policy body checks `CURRENT_ROLE()` — that is how tags connect to roles.
- Row policy `RAP_COUNTY_SCOPE` checks `ROLE_COUNTY_ENTITLEMENTS` by `CURRENT_ROLE()`.

SCIM: Terraform creates the Snowflake-side integration (`DHCS_SCIM_AZURE`).
IdP group → role mapping is in `docs/SCIM_MAPPING.md`. The Entra/Okta app
and the bearer token are manual — Terraform cannot create them.

## Prerequisites

- Snowflake account, reactivated. You must be able to use `ACCOUNTADMIN`.
  Trial accounts expire — reactivate it *before* the timed build, not during it.
- Terraform >= 1.5. Install: https://developer.hashicorp.com/terraform/install
  or `brew install terraform` (Mac) / `winget install HashiCorp.Terraform` (Windows).
- Git + GitHub account. Optional: GitHub CLI (`gh`).
- VS Code (optional, recommended): Terraform extension by HashiCorp,
  Snowflake extension. Open this folder as the workspace.

## Run it — CLI

```bash
# 1. Clone / enter the repo (see "Push to GitHub" below for first push)
cd dhcs-homework/terraform
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars: snowflake_account, snowflake_user, admin_user_name, scim_client
# Auth: export SNOWFLAKE_PASSWORD='...'  (do NOT put it in the file if you can avoid it)

terraform init
terraform plan
terraform apply   # type yes

# 2. Seed + attach policies + provisioning (Snowsight, ACCOUNTADMIN, warehouse DHCS_HOMEWORK_WH)
# Run in order:
#   sql/01_seed_data.sql
#   sql/04_tag_policy_fallback.sql
#   sql/02_provisioning.sql
#   sql/03_demo.sql
```

## Run it — VS Code

1. Open this folder in VS Code.
2. Terminal → New Terminal, `cd terraform`, then the same `init / plan / apply` above.
3. Use the Snowflake VS Code extension (or Snowsight Worksheets) to run
   the `sql/` files in order. Set warehouse to `DHCS_HOMEWORK_WH` first.
4. Start the warehouse before the interview — it resumes in seconds on XS,
   but do not let the first demo query be the warm-up.

## Verify (2 minutes)

```sql
USE ROLE DHCS_COUNTY_ANALYST_LA;
SELECT * FROM "CADHCS-Homework".CONSUMER.VW_COUNTY_ANALYST_LA;
-- expect 4 rows, Los Angeles only, names masked, DOB year-only, SUD_FLAG NULL

USE ROLE DHCS_AUDITOR;
SELECT DECISION, COUNT(*) FROM "CADHCS-Homework".AUDIT.ACCESS_DECISIONS GROUP BY DECISION;
```

## Live change (the 12-minute interview segment)

These are one-line edits, by design:

- **Add a county:** `INSERT INTO CURATED.ROLE_COUNTY_ENTITLEMENTS VALUES ('DHCS_COUNTY_ANALYST_LA','Fresno','County behavioral health operations',TRUE);`
  No view rewrite. Row policy picks it up immediately.
- **Tighten masking:** edit `MASK_PHI_VARCHAR` in `terraform/policies.tf`,
  `terraform apply`, or `ALTER MASKING POLICY ...` in Snowsight.
- **Add a field:** add the column in `terraform/tables.tf`, tag it in
  `sql/04_tag_policy_fallback.sql` (`ALTER TABLE ... SET TAG ...`),
  re-run the demo. Untagged PHI is the failure mode — see `docs/TAKEHOME_README.md`.

## Push to GitHub

This folder is a git repo ready to push. It has never been pushed — no
remote is configured yet, and no credentials are stored here.

```bash
cd dhcs-homework
git status
# create the repo on GitHub first (web, or: gh repo create dhcs-homework --private --source=. --remote=origin)
git remote add origin https://github.com/<your-username>/dhcs-homework.git
git branch -M main
git push -u origin main
```

Private repo recommended — this is interview work, and the code names
your persona roles. Do not push `terraform.tfvars`, `*.tfstate`, or any
`.pem` / `.p8` key. `.gitignore` already excludes them.

## What is faked / cut

- Synthetic data only. No real PHI/PII, no production data.
- Identity is Snowflake roles. Real IdP/SSO is stubbed; SCIM integration
  exists but no live Entra/Okta tenant is wired up in this slice.
- `ACCOUNTADMIN` is exempt in masking policies for setup/testing only.
  In production that exemption must go.
- Part 2 consent is not checked against a consent table — SUD fields are
  suppressed for all consumers. A real consent check is the next build.
- No CI/CD, no state backend (local `terraform.tfstate`), no tests beyond
  the demo script. That is deliberate for a 1-hour slice.
- `AUDIT.ACCESS_DECISIONS` has no hash chain in this version — the
  append-only + no-PHI properties are the slice; tamper-evidence is a
  named next step in `docs/TAKEHOME_README.md`.

## Destroy

```bash
cd terraform
terraform destroy   # removes the database, roles, policies, SCIM integration
```

In Snowsight, first drop the row access policy attachment if destroy
complains a policy is still assigned:
`ALTER TABLE "CADHCS-Homework".CURATED.BH_ENCOUNTERS DROP ROW ACCESS POLICY GOVERNANCE.RAP_COUNTY_SCOPE;`

## Troubleshooting

- **Hyphen in `CADHCS-Homework`:** it is a quoted identifier. Always use
  `"CADHCS-Homework"` with double quotes in SQL. Terraform handles this;
  hand-written SQL must quote it.
- **Provider v1 vs v2:** this code pins `~> 1.0`. Provider v2 renamed
  some resources. If you upgrade, read the migration guide first.
- **Tag masking association:** `snowflake_tag_masking_policy_association`
  was deprecated in 0.99.0. This code uses `snowflake_tag.masking_policies`.
  If that field errors on your version, use `sql/04_tag_policy_fallback.sql`.
- **SCIM token:** `SELECT SYSTEM$GENERATE_SCIM_ACCESS_TOKEN('DHCS_SCIM_AZURE');`
  must run as ACCOUNTADMIN in Snowsight. The token is shown once.
- **Warehouse not starting:** `ALTER WAREHOUSE DHCS_HOMEWORK_WH RESUME;`
