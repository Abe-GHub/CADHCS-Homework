#!/usr/bin/env python3
"""Build DHCS_Access_Slice.ipynb from notebooks/01-04 .sql files, in order.
Format follows Snowflake demo notebooks:
  nbformat 4, minor 5, kernelspec streamlit,
  markdown cells: {"name": "md_..."},
  SQL code cells: {"language": "sql", "name": "sql_..."}, outputs [], execution_count null.
One SQL statement per code cell (procedure body kept whole via $$ handling).
Section headers (-- ---- blocks) become markdown cells.
Masking-policy enumeration comments stay IN the SQL cell with the secure
view they document (same cell, -- comments), not as a separate markdown cell.
Commented-out SQL (-- and /* */) is dropped, not executed.
"""
import json, re, uuid, pathlib

BASE = pathlib.Path(__file__).parent
FILES = [
    ("01_Environment_Setup.sql", "1 — Environment Setup",
     "Warehouse, database, schemas, and the 5 persona roles. Run first."),
    ("02_Schema_Creation.sql", "2 — Schema Creation",
     "Tables, classification table, governed secure view (Standard). Masking policy is documented in -- comments in the same cell as the view. No data yet, no grants yet."),
    ("03_Data_Loading.sql", "3 — Data Loading",
     "Seed data (12 synthetic encounters), ICD-10 map, Synthea load (optional), and reporting views."),
    ("04_User_Provisioning_Security.sql", "4 — User Provisioning, Setup, Security",
     "Grants, SCIM, test identities (DHCS_TEST_USER + DHCS_DEMO_SVC service principal), automated provisioning. Demo is the separate DEMO_CADHCS.ipynb, run as DHCS_TEST_USER."),
]

def strip_block_comments(text):
    # Remove /* ... */ blocks, respecting nothing else (no /* inside strings in our SQL)
    return re.sub(r"/\*.*?\*/", "", text, flags=re.S)

def split_statements(sql):
    """Split on ; outside single quotes, double quotes, $$.
    -- comments are KEPT in the cell source (they document the masking
    policy equivalent), attached to the next statement."""
    stmts, buf = [], []
    i, n = 0, len(sql)
    in_sq = in_dq = in_dollar = False
    while i < n:
        if not in_sq and not in_dq and not in_dollar and sql.startswith("--", i):
            j = sql.find("\n", i)
            if j == -1:
                buf.append(sql[i:] + "\n"); i = n
            else:
                buf.append(sql[i:j] + "\n"); i = j + 1
            continue
        if sql.startswith("$$", i) and not in_sq and not in_dq:
            in_dollar = not in_dollar
            buf.append("$$"); i += 2; continue
        ch = sql[i]
        if ch == "'" and not in_dq and not in_dollar:
            # '' escaped quote
            if sql.startswith("''", i):
                buf.append("''"); i += 2; continue
            in_sq = not in_sq
        elif ch == '"' and not in_sq and not in_dollar:
            in_dq = not in_dq
        if ch == ";" and not in_sq and not in_dq and not in_dollar:
            buf.append(";")
            stmt = "".join(buf).strip()
            if stmt and stmt != ";":
                stmts.append(stmt)
            buf = []
            i += 1
            continue
        buf.append(ch); i += 1
    tail = "".join(buf).strip()
    if tail:
        stmts.append(tail)
    return stmts

def parse_file(path):
    """Return list of (kind, text) where kind is 'md' or 'sql' (raw sql chunk)."""
    text = (BASE / "notebooks" / path).read_text()
    text = strip_block_comments(text)
    # Split by divider lines: -- followed by 5+ dashes
    blocks = re.split(r"(?m)^-- -{5,}.*$", text)
    out = []
    for block in blocks:
        lines = block.splitlines()
        md_lines, sql_lines = [], []
        in_md = True
        for line in lines:
            s = line.strip()
            if s == "":
                continue
            if s and set(s) <= set("="):
                continue
            if in_md and (s.startswith("-- ") or s == "--"):
                md_lines.append(re.sub(r"^-- ?", "", line).strip())
            elif s.startswith("--"):
                # inline comment inside SQL section: drop (expectation notes etc.)
                continue
            else:
                in_md = False
                sql_lines.append(line)
        md = "\n".join(l.strip() for l in md_lines).strip()
        # Clean header md: first line is often the file title, keep it
        if md:
            # Drop empty / divider-only artefacts
            md = re.sub(r"\n{3,}", "\n\n", md).strip()
            if md:
                # Masking-policy enumeration belongs IN the SQL cell with the
                # secure view, as -- comments — not as a separate markdown cell.
                if "Masking policy equivalent" in md:
                    sql_lines = ["-- " + l for l in md.split("\n")] + sql_lines
                    md = ""
                else:
                    out.append(("md", md))
        sql = "\n".join(sql_lines)
        if sql.strip():
            out.append(("sql", sql))
    return out

cells = []
md_n = sql_n = 0

def add_md(text):
    global md_n
    md_n += 1
    cells.append({
        "cell_type": "markdown",
        "id": str(uuid.uuid4()),
        "metadata": {"name": f"md_{md_n:02d}", "collapsed": False},
        "source": text,
    })

def add_sql(stmt):
    global sql_n
    sql_n += 1
    cells.append({
        "cell_type": "code",
        "id": str(uuid.uuid4()),
        "metadata": {"language": "sql", "name": f"sql_{sql_n:03d}", "collapsed": False},
        "outputs": [],
        "execution_count": None,
        "source": stmt if stmt.rstrip().endswith(";") else stmt + ";",
    })

add_md("# CA-DHCS Homework — Enterprise Data Platform Access Slice\n\n"
       "Snowsight Notebook, SQL only, **Standard Edition**. **Run top to bottom, in order.**\n\n"
       "1. Environment Setup → 2. Schema Creation → 3. Data Loading → "
       "4. User Provisioning, Setup, Security\n\n"
       "Secure views route: masking policies / row access policies / TAGs need Enterprise+, so masking is enforced in the governed secure view, and the masking-policy version is enumerated in -- comments in the same cell as that view. Full strategy: docs/ENTERPRISE_MASKING_STRATEGY.md\n\n"
       "Synthetic data only — no real PHI/PII. Run as ACCOUNTADMIN unless a cell says `USE ROLE`.\n\n"
       "Source: the 4 split files in `notebooks/01`–`04`, merged here in the same sequence. "
       "Terraform in `terraform/` is the appendix, not the demo path.")

for fname, title, desc in FILES:
    add_md(f"## {title}\n\n{desc}")
    for kind, text in parse_file(fname):
        if kind == "md":
            # Drop divider / file-header artefacts, keep section text
            lines = [l for l in text.split("\n") if l.strip() and set(l.strip()) != set("=")]
            text = "\n".join(lines).strip()
            if not text:
                continue
            # Skip the file-header title block (already covered by the ## above)
            first = text.split("\n")[0].strip()
            if first.startswith("CADHCS-Homework") or first.startswith("CA-DHCS"):
                continue
            # Turn a bare section title into a ### heading
            if len(text.split("\n")) == 1 and not text.startswith("#"):
                text = "### " + text
            add_md(text)
        else:
            for stmt in split_statements(text):
                # Skip empty / comment-only statements (no executable SQL)
                code = re.sub(r"(?m)^--.*$", "", stmt).strip()
                if not code or code == ";":
                    continue
                add_sql(stmt)

nb = {
    "metadata": {"kernelspec": {"display_name": "Streamlit Notebook", "name": "streamlit"}},
    "nbformat": 4,
    "nbformat_minor": 5,
    "cells": cells,
}

out = BASE / "notebooks" / "DHCS_Access_Slice.ipynb"
out.write_text(json.dumps(nb, indent=2) + "\n")
print(f"Wrote {out} — {len(cells)} cells: {md_n} markdown, {sql_n} SQL")
for c in cells:
    src = c["source"]
    first = src.split("\n")[0][:100]
    print(f"  {c['cell_type']:8} {c['metadata'].get('name',''):10} {first}")

# --- DEMO_CADHCS.ipynb: the demo, as DHCS_TEST_USER ---
# Built from notebooks/DEMO_CADHCS.sql with the same parse/split helpers.
# Separate notebook = the user switch: no SQL statement switches user.
cells = []
md_n = sql_n = 0

add_md("# DEMO — CA-DHCS Homework Access Slice\n\n"
       "Snowsight Notebook, SQL only, **Standard Edition**. **Run as DHCS_TEST_USER, top to bottom.**\n\n"
       "Prerequisite: run `DHCS_Access_Slice.ipynb` first, as ACCOUNTADMIN, top to bottom. Then stop in the admin session, log in as `DHCS_TEST_USER` in a private/incognito Snowsight window, and open this notebook there.\n\n"
       "Synthetic data only — no real PHI/PII. No ACCOUNTADMIN in this notebook.")

for kind, text in parse_file("DEMO_CADHCS.sql"):
    if kind == "md":
        lines = [l for l in text.split("\n") if l.strip() and set(l.strip()) != set("=")]
        text = "\n".join(lines).strip()
        if not text:
            continue
        first = text.split("\n")[0].strip()
        if first.startswith("DEMO_CADHCS") or first.startswith("CA-DHCS"):
            continue
        if len(text.split("\n")) == 1 and not text.startswith("#"):
            text = "### " + text
        add_md(text)
    else:
        for stmt in split_statements(text):
            code = re.sub(r"(?m)^--.*$", "", stmt).strip()
            if not code or code == ";":
                continue
            add_sql(stmt)

add_md("## Live change — try this in the interview (12 min)\n\n"
       "Do this in your **admin** session, not as `DHCS_TEST_USER`:\n\n"
       "1. **Add a county:** `INSERT INTO CURATED.ROLE_COUNTY_ENTITLEMENTS VALUES "
       "('DHCS_COUNTY_ANALYST_LA','Fresno','County behavioral health operations',TRUE);` "
       "Then re-run UC3 in this demo notebook — now GRANTED, Fresno appears. No view rewrite.\n\n"
       "2. **Tighten masking:** edit the CASE in `CONSUMER.VW_BH_ENCOUNTERS_GOVERNED`, re-run the county view — "
       "one view, every consumer follows. Enterprise equivalent: edit one masking policy instead (see docs/ENTERPRISE_MASKING_STRATEGY.md).")

demo_nb = {
    "metadata": {"kernelspec": {"display_name": "Streamlit Notebook", "name": "streamlit"}},
    "nbformat": 4,
    "nbformat_minor": 5,
    "cells": cells,
}

demo_out = BASE / "notebooks" / "DEMO_CADHCS.ipynb"
demo_out.write_text(json.dumps(demo_nb, indent=2) + "\n")
print(f"Wrote {demo_out} — {len(cells)} cells: {md_n} markdown, {sql_n} SQL")
for c in cells:
    src = c["source"]
    first = src.split("\n")[0][:100]
    print(f"  {c['cell_type']:8} {c['metadata'].get('name',''):10} {first}")
