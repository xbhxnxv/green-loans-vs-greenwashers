# Phase 3: Building the PostgreSQL database

This guide takes you from "nothing installed" to "database loaded and checked". Total time: about 30 minutes, most of it the PostgreSQL installer.

## 1. What we are trying to achieve, and why

We are moving five CSV files into a **relational database** and putting guard rails around them. Then we prove the data is clean before any analysis.

- **Why a database and not just CSVs?** The questions we ask later ("green exposure by bank to high-GDS borrowers") need data from several files joined together. A database does that reliably, and its rules (keys and constraints) stop bad data getting in.
- **Why checks before analysis?** A wrong join can double-count loans and every chart would still look plausible. Banks run data-quality checks on every refresh for this reason.

## 2. Database concepts in plain language

| Term | Meaning here |
|---|---|
| Table | One CSV turned into a grid with fixed column types. |
| **Primary key (PK)** | The column that identifies a row uniquely, such as `loan_id`. Two rows can't share it. |
| **Foreign key (FK)** | A column that must match a PK in another table. `loans.company_id` must exist in `companies`, so a loan can't point at a company that doesn't exist. |
| **Constraint** | A rule the database enforces: `NOT NULL` (must be filled), `UNIQUE`, `CHECK` (e.g. amount > 0). |
| Composite key | A key made of two columns. `gds_scores` uses `(company_id, fiscal_year)`, so a company can have only one score per year. |
| Index | A lookup shortcut that speeds up joins. |

### How the five tables connect

```mermaid
erDiagram
    sector_transition_risk ||--o{ companies : "rates"
    companies ||--o{ gds_scores : "has yearly"
    companies ||--o{ loans : "borrows"
    banks ||--o{ loans : "lends"
```

Reading it: one transition sector has many companies, one company has up to two GDS rows and many loans, and one bank has many loans. The `loans` table stores only the keys `bank_id` and `company_id`. Names, sectors and GDS are looked up with JOINs rather than copied in, which is the correct relational design (no duplicated information).

## 3. Install the tools (Windows)

1. Download the PostgreSQL installer for Windows from <https://www.postgresql.org/download/windows/> (EDB installer, version 16 or 17).
2. Run it. Keep all the default components ticked: **PostgreSQL Server, pgAdmin 4, Command Line Tools**.
3. When asked for a password for the `postgres` user, choose one and **write it down**. Keep port `5432`.
4. Finish the installer. You can skip Stack Builder.

Check it worked. Open **PowerShell** and run:

```powershell
& "C:\Program Files\PostgreSQL\17\bin\psql.exe" --version
```

(Use `16` instead of `17` if you installed version 16.) You should see `psql (PostgreSQL) 17.x`.

Optional convenience: add `C:\Program Files\PostgreSQL\17\bin` to your PATH so you can type just `psql`. The commands below assume you did. If you didn't, replace `psql` with the full `& "C:\Program Files\PostgreSQL\17\bin\psql.exe"`.

## 4. Create the database and load the data

Open PowerShell and go to the project folder (the quotes matter because of the spaces):

```powershell
cd "<project folder>"
```

Run these four commands in order. Each asks for your `postgres` password.

```powershell
psql -U postgres -c "CREATE DATABASE green_loans;"
psql -U postgres -d green_loans -f sql/schema.sql
psql -U postgres -d green_loans -f sql/load_data.sql
psql -U postgres -d green_loans -f sql/00_data_quality.sql
```

What each does:
1. Creates an empty database named `green_loans`.
2. Builds the five tables and their rules. (`NOTICE: table ... does not exist, skipping` messages on the first run are normal.)
3. Copies the CSV files in. Order matters: parent tables first, so foreign keys are satisfied.
4. Runs the quality checks.

### Expected output

After `load_data.sql` you should see:

| table_name | rows |
|---|---|
| sector_transition_risk | 16 |
| companies | 99 |
| gds_scores | 193 |
| banks | 3 |
| loans | 1500 |

After `00_data_quality.sql` you should see a 36-row table where **every row says PASS or INFO and none says FAIL**. The three INFO rows are known features of the real data:
- `companies.industry` is empty (the dissertation has no industry field),
- 5 companies have no FY2022-23 score (Godrej Consumer, ICICI Lombard, Nestle India, Oracle Financial, SBI),
- Energy is split across different risk levels (our decision).

### Optional: use pgAdmin instead

pgAdmin is the visual tool. Open it, connect to your server, right-click **Databases > Create > Database**, name it `green_loans`. Then right-click it, open **Query Tool**, and use the folder icon to open and run `schema.sql`, then `00_data_quality.sql`. The Query Tool cannot run `\copy`, so load data with step 3 above in PowerShell. (Or right-click each table > Import/Export Data, choose the CSV, tick Header, and load in this order: sector_transition_risk, companies, gds_scores, banks, loans.)

## 5. Reading `schema.sql` clause by clause

- `DROP TABLE IF EXISTS ... CASCADE;` deletes an old version so the script can be re-run cleanly.
- `CREATE TABLE name ( ... );` defines columns as `column_name TYPE rules`.
- `VARCHAR(n)` is text up to n characters. `NUMERIC(14,2)` is an exact number with 2 decimals (right for money). `DATE`, `BOOLEAN` (true/false), `INTEGER` are what they sound like.
- `PRIMARY KEY` makes the column unique and mandatory. `NOT NULL` means it can't be blank. `UNIQUE` means no repeats.
- `REFERENCES companies (company_id)` is the foreign key. It says "this value must exist in that table."
- `CHECK (...)` is a custom rule, for example `CHECK (loan_amount_gbp > 0)`.
- `CONSTRAINT gds_equals_zlps_minus_zops CHECK (ABS(gds - (z_lps - z_ops)) < 0.00001)` re-confirms the dissertation formula on every row. It is a test only. The scores themselves are never recalculated.
- `COMMENT ON TABLE` stores a note in the database itself, including the REAL / SYNTHETIC label.
- `CREATE INDEX` speeds up joins on the loan table.

The finer business rules (green discount 10 to 40 bps, non-green exactly 0, rate arithmetic) are deliberately left to `00_data_quality.sql` so a breach shows up in a report instead of just being refused.

## 6. Reading `00_data_quality.sql`

It builds one list of checks with `WITH checks AS ( ... UNION ALL ... )`. Each line counts the problem rows, for example "loans whose company_id is not in companies", using `NOT EXISTS` or `LEFT JOIN ... WHERE x IS NULL`. The final `SELECT` compares the count with what we expect and prints PASS, FAIL or INFO. The top of the file explains every check: what it detects, why it matters, and how to investigate a FAIL. Investigation queries are at the bottom.

## 7. How I verified this

I ran the scripts on a real PostgreSQL 16 server: the schema built without errors, all 1,500 loans and 193 GDS rows loaded, and every check passed. Then I proved the checks actually work by loading deliberately broken rows into a scratch copy (a loan with a fake bank, a duplicate loan ID, a negative amount, a non-green loan with a discount, a duplicate GDS company-year, a wrong GDS value, an unmapped sector). 13 checks flagged FAIL, as they should. I also confirmed the live constraints reject bad inserts.

## 8. Common errors

| Message | Cause and fix |
|---|---|
| `psql is not recognized` | PostgreSQL's `bin` folder isn't on PATH. Use the full path shown in section 3. |
| `password authentication failed` | Wrong `postgres` password. Reset it in the installer or pgAdmin. |
| `could not open file "data/loans.csv"` | You ran `load_data.sql` from the wrong folder. `cd` into the project root first. |
| `violates foreign key constraint` while loading | Tables loaded out of order, or a CSV changed. Re-run `schema.sql`, then `load_data.sql`. |
| `database "green_loans" already exists` | Fine. Skip the create step. |
| Mojibake in console text | Cosmetic. The files are plain ASCII, so the data is unaffected. |

## 9. How this is used in real banks

Credit and ESG risk teams keep loan, borrower and rating data in relational databases. Keys prevent double-counting, constraints stop bad data entering, and automated data-quality checks run on every refresh. They are also a standard model-risk and audit expectation, because regulators ask how a reported number can be traced back to its source.
