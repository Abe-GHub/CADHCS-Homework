# Test User and Service Principal — Demo / Testing Identities

## The two identities

| Identity | Snowflake type | How it authenticates | Can log into Snowsight? | Use for |
|---|---|---|---|---|
| `DHCS_TEST_USER` | PERSON | Password (set by you, in Snowsight) | Yes — log in as this user | Interactive demo/testing in Snowsight |
| `DHCS_DEMO_SVC` | SERVICE | RSA key pair, or External OAuth via Entra | No | Programmatic demo/testing (SnowSQL, drivers, apps) |

Both are created in Notebook 04 (`04_User_Provisioning_Security.sql`, Test identities section), as `SECURITYADMIN`. Both are granted all five persona roles for testing — production would grant one role per real user via SCIM. Say that in the review.

No password, private key, client secret, Application ID, or Tenant ID is in this repo. Placeholders only.

## 1. Interactive test user — DHCS_TEST_USER

1. Run Notebook 04 through the Test identities section. It creates the user with no password.
2. In Snowsight, as ACCOUNTADMIN / SECURITYADMIN: **Admin > Users > DHCS_TEST_USER > Reset password**. Set a temporary password. Never put it in the notebook or GitHub.
3. **Switch user — open the separate demo notebook.** The demo lives in its own notebook, `notebooks/DEMO_CADHCS.ipynb` (source `notebooks/DEMO_CADHCS.sql`), because no SQL statement can switch user in-session — the notebook split *is* the switch. Stop in the admin session, open Snowsight in a private/incognito window, log in as `DHCS_TEST_USER`, open `DEMO_CADHCS.ipynb` there, and run it top to bottom.
4. Its first verification cell proves the switch — it must show `DHCS_TEST_USER`:
   ```sql
   USE ROLE DHCS_COUNTY_ANALYST_LA;
   SELECT CURRENT_USER() AS SNOWFLAKE_USER,
          CASE WHEN CURRENT_USER() = 'DHCS_TEST_USER' THEN 'OK — testing as DHCS_TEST_USER'
               ELSE 'STOP — still ' || CURRENT_USER() || '. Log in as DHCS_TEST_USER and re-run from here.' END AS USER_CHECK,
          CURRENT_ROLE() AS ROLE_CONTEXT;
   ```
   `USE ROLE` alone does **not** switch user — it switches role only. That is why the demo does not start with a `USE ROLE` in the admin session.
5. The demo (UC1/UC2/UC3, audit tail) then runs entirely as `DHCS_TEST_USER` in `DEMO_CADHCS.ipynb`, with no `ACCOUNTADMIN` role anywhere. That works because the procedure runs `EXECUTE AS OWNER` (Snowflake default), and the persona roles were granted `USAGE` on the procedure and on the `CURATED` schema — without those grants, `CALL` as the test user fails.
6. Switch persona in the same test-user session: `USE ROLE DHCS_COUNTY_ANALYST_LA;` then query `VW_COUNTY_ANALYST_LA` — expect 4 LA rows, names masked, DOB year-only, SUD_FLAG NULL. `USE ROLE DHCS_STATE_PROGRAM_ANALYST;` then query `VW_STATE_PROGRAM_ANALYST` — 12 rows, unmasked minimum-necessary PHI. `USE ROLE DHCS_EXTERNAL_RESEARCHER;` then query the de-identified aggregate view only.
7. Live change (add a county, tighten masking) is an admin action: do it in the admin session, then re-run `DEMO_CADHCS.ipynb` as `DHCS_TEST_USER` to see it take effect.
8. After the demo, reset or drop the user: `DROP USER IF EXISTS DHCS_TEST_USER;` (as SECURITYADMIN).

Note: `USE ROLE` in your own session switches the **role**, not the **user** — `CURRENT_USER()` still shows your login. Logging in as `DHCS_TEST_USER` is the true user switch. The access logic checks `CURRENT_ROLE()`, so both prove the same enforcement, at different identity depths.

## 2. Service principal — DHCS_DEMO_SVC, key pair

Snowflake is phasing out password sign-in for service users. Use a key pair.

1. On your laptop:
   ```bash
   openssl genrsa 2048 | openssl pkcs8 -topk8 -v2 aes-256-cbc -inform PEM -out dhcs_demo_svc_rsa_key.p8
   openssl rsa -in dhcs_demo_svc_rsa_key.p8 -pubout -out dhcs_demo_svc_rsa_key.pub
   ```
   Keep `dhcs_demo_svc_rsa_key.p8` private. Never commit it.
2. Print the public key on one line, without the `-----BEGIN/END PUBLIC KEY-----` lines.
3. As SECURITYADMIN in Snowflake:
   ```sql
   ALTER USER DHCS_DEMO_SVC SET RSA_PUBLIC_KEY = '<paste-one-line-public-key>';
   ```
4. Verify the fingerprint matches:
   ```bash
   openssl rsa -pubin -in dhcs_demo_svc_rsa_key.pub -outform DER | openssl dgst -sha256 -binary | openssl enc -base64
   ```
   ```sql
   DESC USER DHCS_DEMO_SVC;
   ```
5. Connect as the service principal:
   ```bash
   snowsql -a <account-identifier> -u DHCS_DEMO_SVC --private-key-path ./dhcs_demo_svc_rsa_key.p8 \
     -r DHCS_COUNTY_ANALYST_LA -w DHCS_HOMEWORK_WH -d "CADHCS-Homework"
   ```
   Then run the same demo queries as in section 1. The service user sees only what its role sees.
6. Rotate / revoke: `ALTER USER DHCS_DEMO_SVC UNSET RSA_PUBLIC_KEY;` or `DROP USER IF EXISTS DHCS_DEMO_SVC;`.

## 3. Entra service principal / Application ID — External OAuth, client credentials flow

This is the "application ID" in the Entra sense. It is **not** a Snowflake object — it is created in Entra ID, then Snowflake trusts its tokens. No Entra app exists yet for this homework; create it in the Entra admin center, then paste its IDs into the integration below. Record the IDs outside this repo.

### 3a. In Entra ID — resource app (represents Snowflake)

1. Entra admin center > **App registrations > New registration**. Name: `DHCS-Snowflake-Resource`.
2. **Expose an API > Add** — save the Application ID URI, default `api://<resource-application-id>`.
3. **App roles > Create app role**, one per Snowflake role the client may use. Value syntax: `session:role:<role_name>`, e.g. `session:role:DHCS_COUNTY_ANALYST_LA`, `session:role:DHCS_STATE_PROGRAM_ANALYST`, `session:role:DHCS_EXTERNAL_RESEARCHER`.
4. **Overview > Endpoints** — open the OpenID Connect metadata document, copy `jwks_uri`: `https://login.microsoftonline.com/<tenant-id>/discovery/v2.0/keys`.

### 3b. In Entra ID — client app (the service principal that calls Snowflake)

1. **App registrations > New registration**. Name: `DHCS-Snowflake-Demo-Client`.
2. **Certificates & secrets > Client secrets > New client secret**. Copy the secret value once — it is shown only once.
3. **API permissions > Add a permission > APIs my organization uses** — select the resource app from 3a, add permissions, grant admin consent.
4. **Overview** — copy **Application (client) ID** and **Directory (tenant) ID**. These are the Application ID / Tenant ID for the integration below.

Record, outside this repo:
- Resource Application ID URI: `api://<resource-application-id>`
- Client Application (client) ID: `<client-application-id>`
- Client secret: `<client-secret>` (shown once)
- Tenant ID: `<tenant-id>`
- Token endpoint: `https://login.microsoftonline.com/<tenant-id>/oauth2/v2.0/token`
- Scope: `api://<resource-application-id>/.default`

### 3c. In Snowflake — External OAuth integration (template, fill in your IDs first)

```sql
USE ROLE ACCOUNTADMIN;

CREATE SECURITY INTEGRATION IF NOT EXISTS DHCS_EXTERNAL_OAUTH_ENTRA
  TYPE = EXTERNAL_OAUTH
  ENABLED = TRUE
  EXTERNAL_OAUTH_TYPE = AZURE
  EXTERNAL_OAUTH_ISSUER = 'https://sts.windows.net/<tenant-id>/'
  EXTERNAL_OAUTH_JWS_KEYS_URL = 'https://login.microsoftonline.com/<tenant-id>/discovery/v2.0/keys'
  EXTERNAL_OAUTH_TOKEN_USER_MAPPING_CLAIM = 'sub'
  EXTERNAL_OAUTH_SNOWFLAKE_USER_MAPPING_ATTRIBUTE = LOGIN_NAME
  EXTERNAL_OAUTH_ANY_ROLE_MODE = 'ENABLE';

ALTER SECURITY INTEGRATION DHCS_EXTERNAL_OAUTH_ENTRA
  SET EXTERNAL_OAUTH_AUDIENCE_LIST = ('api://<resource-application-id>');
```

Notes:
- The Snowflake user the token maps to must exist — for the client-credentials flow, that is `DHCS_DEMO_SVC` (created in Notebook 04). The token's `sub` claim must map to its login name; adjust the mapping claim / attribute to your Entra setup if your tenant issues a different claim.
- The role in the token comes from the app role (`session:role:<role>`) in 3a. Only roles granted to `DHCS_DEMO_SVC` can be used.
- Get a token (client credentials flow) with the client ID + secret from 3b, then connect to Snowflake with that token as the OAuth authenticator. Do not paste a token or secret into the notebook.

### 3d. What this proves in the demo

- A machine identity (service principal) gets exactly the same role-scoped, masked view as a human county analyst — no standing ACCOUNTADMIN, no password.
- Revocation is at the Entra app / Snowflake user level: disable the Entra app or drop `DHCS_DEMO_SVC`, and the token stops working. Audit rows remain.

## Cleanup

```sql
USE ROLE SECURITYADMIN;
DROP USER IF EXISTS DHCS_TEST_USER;
DROP USER IF EXISTS DHCS_DEMO_SVC;
USE ROLE ACCOUNTADMIN;
DROP SECURITY INTEGRATION IF EXISTS DHCS_EXTERNAL_OAUTH_ENTRA;
```

Also delete the Entra app registrations when the homework is done, and delete the local private key file.
