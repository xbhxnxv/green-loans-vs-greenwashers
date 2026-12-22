"""
export_sql_outputs.py
=====================
Runs every analysis query in sql/01_*.sql ... sql/10_*.sql against the PostgreSQL
database and saves each result as a CSV file in sql_outputs/.

How it works, in plain words
----------------------------
1. Each query in the SQL files has a label line like:   -- @result: 01_bank_exposure
   or (for the Power BI model tables in sql/11_powerbi_views.sql):  -- @export: fact_loans
2. This script finds each label, takes the query underneath it, asks PostgreSQL
   to run it, and writes the answer to  sql_outputs/<label>.csv  (or powerbi/data/<label>.csv)
3. Those CSV files are what Power BI Desktop (or Excel) opens.
NOTE: run  sql/11_powerbi_views.sql  once first, so the views exist.

It does not change any data. It only reads.

Usage (from the project root):
    python python/export_sql_outputs.py --dbname green_loans --user postgres
Optional: --host, --port, --psql (full path to psql if it is not on PATH).
The password is read from the PGPASSWORD environment variable if needed.
"""

import argparse
import re
import subprocess
import sys
from pathlib import Path

MARK = re.compile(r"^-- @(result|export):\s*(\S+)\s*$", re.M)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dbname", default="green_loans")
    ap.add_argument("--user", default="postgres")
    ap.add_argument("--host", default=None)
    ap.add_argument("--port", default=None)
    ap.add_argument("--psql", default="psql")
    ap.add_argument("--out", default="sql_outputs")
    a = ap.parse_args()

    root = Path(__file__).resolve().parent.parent
    out = root / a.out                      # SQL result files
    pbi = root / "powerbi" / "data"         # Power BI model tables (labelled "@export")
    out.mkdir(exist_ok=True)
    pbi.mkdir(parents=True, exist_ok=True)

    files = sorted(p for p in (root / "sql").glob("[0-9][0-9]_*.sql") if not p.name.startswith("00_"))
    n = 0
    for f in files:
        text = f.read_text(encoding="utf-8")
        marks = list(MARK.finditer(text))
        for i, m in enumerate(marks):
            end = marks[i + 1].start() if i + 1 < len(marks) else len(text)
            lines = text[m.end():end].splitlines()
            # drop blank and comment lines at the END of the block (they belong to the next section)
            while lines and (not lines[-1].strip() or lines[-1].lstrip().startswith("--")):
                lines.pop()
            query = "\n".join(lines).strip().rstrip(";").strip()
            cmd = [a.psql, "-X", "-q", "-d", a.dbname, "-U", a.user, "-v", "ON_ERROR_STOP=1",
                   "-c", f"COPY (\n{query}\n) TO STDOUT WITH (FORMAT csv, HEADER true)"]
            if a.host:
                cmd += ["-h", a.host]
            if a.port:
                cmd += ["-p", str(a.port)]
            r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8")
            if r.returncode != 0:
                print(f"FAILED {m.group(2)} ({f.name}):\n{r.stderr}")
                sys.exit(1)
            ((pbi if m.group(1) == "export" else out) / f"{m.group(2)}.csv").write_text(r.stdout, encoding="utf-8", newline="")
            rows = max(r.stdout.count("\n") - 1, 0)
            print(f"{m.group(2):<48} {rows:>5} rows")
            n += 1
    print(f"\nSaved {n} result files to {out}")


if __name__ == "__main__":
    main()
