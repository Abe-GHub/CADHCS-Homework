# Synthea Mapping — for the slice

Decision: Synthea is the source for the slice. CMS DE-SynPUF is kept as
a shape reference only (Medicare, ICD-9, 2008-2010, large files).
T-MSIS TAF is the real Medicaid source DHCS uses, but it needs a ResDAC
data use agreement — not usable in a 1-hour homework.

Synthea is MITRE open-source, synthetic, no real PHI. Generate 100
California patients, reproducible with a seed. CSV export only.

## Generate (outside the timed hour, or as step 0)

Prerequisites: Java JDK 17+ (`java -version`), git.

```bash
git clone https://github.com/synthetichealth/synthea.git
cd synthea
# CSV export on — edit src/main/resources/synthea.properties:
#   exporter.csv.export = true
# or pass it on the command line (see run command below)
./run_synthea -p 100 -s 12345 California --exporter.csv.export=true
ls output/csv/
# expect: patients.csv encounters.csv conditions.csv claims.csv
#   claims_transactions.csv payers.csv payer_transitions.csv
#   providers.csv organizations.csv observations.csv medications.csv procedures.csv
```

Notes:
- `-p 100` = 100 patients. `-s 12345` = fixed seed, reproducible.
- `California` = state. Synthea generates City / County / FIPS from CA geography.
- Keep the run small. 100 patients is enough for membership counts,
  claim volume, and ICD grouping. 1,000+ is unnecessary for the demo.
- Do NOT use the pre-generated SyntheaMass 1M population for this slice.

## File → Snowflake table mapping

Staging schema is `RAW` (Terraform: `terraform/synthea.tf`).
Only the columns the homework needs are staged — full dictionary is
https://github.com/synthetichealth/synthea/wiki/CSV-File-Data-Dictionary

| Synthea CSV | Snowflake staging | Key columns staged | Homework domain |
|---|---|---|---|
| `patients.csv` | `RAW.SYNTHEA_PATIENTS` | Id, BirthDate, First, Last, SSN, City, State, County, FIPS, Zip, Gender, Race, Ethnicity | 1. Member |
| `claims.csv` | `RAW.SYNTHEA_CLAIMS` | Id, Patient ID, Provider ID, Primary Patient Insurance ID, Diagnosis1-8, Service Date, Status1, Outstanding1, HealthcareClaimTypeID1 | 2. Claims |
| `claims_transactions.csv` | `RAW.SYNTHEA_CLAIM_TXNS` | Id, Claim ID, Patient ID, Type, Amount, Procedure Code, DiagnosisRef1, Units | 2. Claims (line) |
| `payer_transitions.csv` | `RAW.SYNTHEA_PAYER_TRANSITIONS` | Patient, Member ID, Start_Year, End_Year, Payer, Ownership | 3. Eligibility |
| `payers.csv` | `RAW.SYNTHEA_PAYERS` | Id, Name, Ownership, Unique_Customers, Member_Months | 3. Eligibility |
| `conditions.csv` | `RAW.SYNTHEA_CONDITIONS` | Patient, Encounter, Start, Stop, System, Code, Description | 4. Clinical |
| `encounters.csv` | `RAW.SYNTHEA_ENCOUNTERS` | Id, Patient, Start, EncounterClass, Code, Description, Total_Claim_Cost, Payer_Coverage, ReasonCode, ReasonDescription | 4. Clinical |

Join keys (all UUIDs from Synthea):
- `patients.Id = claims.[Patient ID] = conditions.Patient = encounters.Patient`
- `claims.Id = claims_transactions.[Claim ID]`
- `payers.Id = payer_transitions.Payer`
- `encounters.Id = claims.[Appointment ID] = conditions.Encounter`

## ICD codes — the sensitivity step

Synthea CSV codes are SNOMED-CT, not ICD-10. Do not pretend otherwise.
`conditions.Code` / `claims.Diagnosis1` are SNOMED codes with a
`Description` (e.g. "Major depressive disorder").

For this slice, ICD-10 is added by a mapping table, not by Synthea:
`CURATED.ICD10_MAP` — `DESCRIPTION_KEYWORD | ICD10_CODE | ICD10_DESCRIPTION | IS_PART2`

Mapping is by description keyword (not by hardcoding a SNOMED code we
have not verified), with manual review. Example rows in
`sql/06_synthea_curated_and_reporting.sql`:

| Keyword | ICD-10 | Description | Part 2? |
|---|---|---|---|
| depress | F32.1 | Major depressive disorder, single episode, moderate | No |
| alcohol | F10.20 | Alcohol use, unspecified, uncomplicated | Yes |
| opioid | F11.20 | Opioid use, unspecified, uncomplicated | Yes |
| anxiety | F41.1 | Generalized anxiety disorder | No |
| schizophrenia | F20.9 | Schizophrenia, unspecified | No |
| bipolar | F31.9 | Bipolar disorder, unspecified | No |
| post-traumatic / PTSD | F43.12 | Post-traumatic stress disorder, chronic | No |
| substance | F19.20 | Other psychoactive substance use, uncomplicated | Yes |
| drug abuse | F19.20 | Other psychoactive substance use, uncomplicated | Yes |

Rules:
- `IS_PART2 = Yes` → tag `PART2`, masking policy `MASK_PART2_VARCHAR`
  suppresses it for all consumer roles. That is the HIPAA-level rise:
  a SUD diagnosis code + a member = Part 2 PHI, not just PHI.
- Any `ICD10_CODE` + `MEMBER_ID` together → tag `PHI`.
- `ICD10_CODE` alone, aggregated with no member linkage → lower
  sensitivity, allowed in the researcher aggregate view.
- Unmapped descriptions → `ICD10_CODE = NULL`, `NEEDS_REVIEW = TRUE`.
  Fail closed: unmapped does not default to non-sensitive.

## Curated mart

`CURATED.BH_ENCOUNTERS_SYNTH` is built from Synthea in
`sql/06_synthea_curated_and_reporting.sql`:

```
patients
  JOIN payer_transitions  (eligibility — Medicaid payer only, see note below)
  JOIN claims             (claim header, Diagnosis1)
  LEFT JOIN conditions    (clinical, for ReasonDescription)
  LEFT JOIN ICD10_MAP     (description keyword -> ICD-10, Part 2 flag)
```

Columns: ENCOUNTER_ID (claim Id), MEMBER_ID (patient Id),
MEMBER_NAME, DATE_OF_BIRTH, COUNTY (patients.County), PROGRAM
(derived: 'Behavioral Health' if ICD is F32/F41/F20/F31/F43, 'Substance Use'
if IS_PART2, else 'General'), DIAGNOSIS_CODE (ICD-10), SUD_FLAG (Y if IS_PART2),
SERVICE_DATE, PROVIDER_NAME (from providers, if loaded, else 'Synthea Provider'),
COST_USD (encounters Total_Claim_Cost or claims Outstanding1).

Tags on the curated mart (same as the 12-row seed):
- MEMBER_ID, MEMBER_NAME, DATE_OF_BIRTH, DIAGNOSIS_CODE → PHI
- MEMBER_NAME → PII
- SUD_FLAG, DIAGNOSIS_CODE where IS_PART2 → PART2
- COUNTY, PROGRAM, SERVICE_DATE, COST_USD → NON_SENSITIVE

Row access policy `RAP_COUNTY_SCOPE` is attached to
`BH_ENCOUNTERS_SYNTH` as well as to the seed `BH_ENCOUNTERS`.
Same policy, same entitlements table — no second policy.

### Medicaid payer filter — check after generation

Synthea payer names vary by run. After generation, check:

```sql
SELECT DISTINCT NAME, OWNERSHIP FROM RAW.SYNTHEA_PAYERS ORDER BY NAME;
```

Filter the curated build to the Medicaid payer (name contains 'Medicaid').
If your run has no payer literally named Medicaid, use the government
payer with the largest `Unique_Customers` and note the name in the demo.
Do not invent a Medicaid payer that is not in the file.

## Reporting — no finance

Only the three persona reports, built as secure views in `CONSUMER`
on top of the curated mart (so row policy + masking still apply):

1. **Membership counts** — `VW_MEMBERSHIP_COUNTS`
   `COUNT(DISTINCT MEMBER_ID)` by COUNTY, PAYER, YEAR.
   Source: `payer_transitions` joined to patients.
   County analyst: LA only. State: statewide. Researcher: aggregates only.
2. **Claim volume** — `VW_CLAIM_VOLUME`
   `COUNT(claim Id)` by COUNTY, PROGRAM, MONTH, CLAIM_TYPE
   (professional vs institutional from HealthcareClaimTypeID1).
3. **ICD codes** — `VW_ICD_COUNTS`
   `GROUP BY ICD10_CODE, ICD10_DESCRIPTION, IS_PART2`,
   `COUNT(claims)`, `COUNT(DISTINCT members)`.
   No MEMBER_ID in this view. That absence is the control:
   code + count is reportable; code + member is PHI.

Finance (paid amounts, revenue, cost) is deliberately NOT reported,
per the brief — `COST_USD` stays in the mart for completeness but is
not in any of the three reporting views.

## Load (Snowflake)

See `sql/05_synthea_generate_and_load.sql`:
1. Create stage `RAW.SYNTHEA_STAGE` (internal stage).
2. Upload CSVs via Snowsight (Data → Add Data) or SnowSQL `PUT`.
3. `COPY INTO` each staging table, `FILE_FORMAT = (TYPE=CSV SKIP_HEADER=1)`.
4. Run `sql/06_synthea_curated_and_reporting.sql` to build the mart + views.
5. Re-run `sql/03_demo.sql` against the Synthea mart (swap the view names
   in the demo — the procedure already handles the same three use-cases).
