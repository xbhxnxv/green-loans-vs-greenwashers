# Green Loans vs Greenwashers: Phase 1 (Project Setup and Data Audit)

*Prepared 21 December 2026. Source: read-only inspection of `<dissertation folder>`. Nothing in that folder was edited, moved or deleted. No synthetic loans have been generated.*

---

## 0. Headline results of the audit

1. **The real data exists, and I found the canonical version.** The GDS values used in your submitted dissertation are in two byte-for-value identical files:
   - `submitted dissertation\GQE_code\data\GDS_FINAL.csv` (the file you submitted)
   - `PowerBI_data\GDS_scores.csv` (same 193 GDS values, plus a sector column)

   I checked them against Table 4.2 of the submitted `dissertation.pdf`: Vedanta FY2023-24 = +4.615 (z(LPS) +0.965, z(OPS) −3.650), BPCL FY2022-23 = +4.507, Tata Steel FY2022-23 = +4.104, Paytm FY2022-23 = −2.667. All match exactly. The maximum difference between the two files across all 193 rows is 0.000000.

2. **Your folder holds four different versions of the GDS, and three of them are stale.** These are the dangerous ones:

   | File | Vedanta FY2023-24 GDS | Status |
   |---|---|---|
   | `PowerBI_data\GDS_scores.csv` / submitted `GDS_FINAL.csv` | **4.615** | **Canonical: matches the dissertation** |
   | `GDS_FINAL.csv` (folder root), `financial data\_analysis_panel.csv` | 5.229 | Intermediate (before the LPS truncation and ESS fixes) |
   | `claude files\GDS_scores.csv`, `GDS_wide_H1.csv`, `GDS_by_company.csv`, `financial data\GDS_with_sector.csv`, and **also `submitted dissertation\GQE_code\data\GDS_scores.csv`** | 6.898 | Superseded (4 Aug pipeline run) |

   I will only ever read the canonical file. Heads-up: the `data\GDS_scores.csv` inside your submitted code package is the old version. It doesn't change the dissertation's numbers, but don't point anyone to that file.

3. **The sample is 99 companies, not 100.** Tata Motors appears in the company universe and in `firm_financials.csv` but has no LPS score, so it has no GDS. I won't invent one. The project will say "99 NIFTY 100 companies".

4. **The GDS direction is confirmed: a higher GDS means a bigger gap where disclosure tone outruns operational performance.** See Section 4.

5. **The dissertation's names differ from the prompt's.** The submitted dissertation uses **Greenwashing Divergence Score** (not "Discrepancy") and **Linguistic Positivity Score** (not "Language Performance Score"). I recommend the portfolio uses the dissertation's names so the two documents agree.

6. **Year-on-year GDS change needs careful framing.** The dissertation states (Section 3.6) that because GDS is standardised *within each fiscal year*, "it is not possible to compare GDS levels directly from year to year." Question 9 and `07_gds_trend.sql` must therefore present change as a **change in relative position within the cohort**, not as an absolute improvement or deterioration. Section 6 covers how.

---

## 1. The project architecture in plain English

Think of the project as a pipeline with five stations. Each one hands a cleaner, more useful product to the next.

```
 REAL research data                 SYNTHETIC banking data
 (your dissertation)                (Python, fixed seed)
 companies + GDS scores             3 fictional banks + ~1,500 loans
            \                          /
             \                        /
              v                      v
        +----------------------------------+
        |  PostgreSQL database (5 tables)   |  <- keys, constraints, data-quality checks
        +----------------------------------+
                        |
                        v
        +----------------------------------+
        |  SQL analysis (10 business Qs)    |  <- saved as views
        +----------------------------------+
                        |
                        v
        +----------------------------------+
        |  Power BI (star schema + DAX)     |  <- 6 dashboard pages
        +----------------------------------+
                        |
                        v
        Findings -> Recommendations -> BRD, deck, README, interview prep
```

- **Real layer:** who the borrowers are and how their ESG language compares with their operations. This comes straight from your dissertation and is never altered.
- **Synthetic layer:** which (fictional) bank lent how much to whom, at what rate, and with what green discount. This is randomly generated, but reproducibly, and it is deliberately **not** steered by GDS.
- **The analytical question** is what happens when you join the two. If high-GDS companies end up holding green-loan exposure, the analysis finds it. It isn't built in.

**Banking context.** A bank's ESG risk team runs the same pattern in practice: it takes its own loan book (here, the synthetic one) and overlays an external ESG signal (here, your GDS) to screen for borrowers that need deeper due diligence.

---

## 2. Software to install

| Tool | Why | Notes |
|---|---|---|
| **Python 3.11 or 3.12** | Generating and validating the loan book | Your machine has Python 3.14 system-wide without pandas, plus a venv in `LPS_pipeline\venv` with pandas. A fresh project venv is cleaner: `python -m venv .venv` then `pip install pandas numpy` |
| **PostgreSQL 16 or 17** + **pgAdmin** | Database and SQL | The EDB Windows installer includes pgAdmin. Write down the password you set for the `postgres` user |
| **Power BI Desktop** | Dashboard | Free from the Microsoft Store (Windows only, which suits you) |
| **VS Code** (optional) | Editing `.py`, `.sql` and `.md` files | Add the Python and SQLTools extensions |
| **Git** + a GitHub account | Final portfolio repo | Can wait until Phase 5 |

DuckDB is the fallback if PostgreSQL fails to install. Every query will be written in PostgreSQL-compatible SQL.

---

## 3. Folder structure

**Recommendation:** create the project **outside** the Dissertation folder, so the portfolio repo never sweeps in dissertation drafts or PDFs:

```
<project folder>\
├── README.md
├── requirements.txt
├── data\            companies.csv, gds_scores.csv, sector_transition_risk.csv, banks.csv, loans.csv
├── python\          generate_loans.py, build_real_tables.py
├── sql\             schema.sql, 00_data_quality.sql, 01 ... 10
├── powerbi\         dashboard.pbix, screenshots\
└── docs\            BRD, user stories, findings deck, metrics dictionary, this audit
```

One supporting script gets added: `python\build_real_tables.py`. It reads the canonical dissertation CSV and writes `companies.csv` and `gds_scores.csv` **verbatim**, so anyone can reproduce exactly how the real tables were extracted.

---

## 4. Methodology confirmed from the submitted dissertation

Source: `submitted dissertation\dissertation.pdf`, Sections 3.5 and 3.6, Section 4.3, Appendix F.5, and `GQE_code\05_score_construction\gds_build.py`.

| Item | What the dissertation actually does |
|---|---|
| Formula | **GDS = z(LPS) − z(OPS)** |
| Standardisation | z-scores **within each fiscal year**, population SD (`ddof=0`). Verified: in each year zLPS and zOPS have mean 0.0000 and SD 1.0000 |
| LPS | FinBERT sentiment on BRSR text (ClimateBERT and Loughran-McDonald as comparators) |
| OPS | Equal-weighted mean of the available z-scored components: Scope 1, Scope 1+2, energy, renewables, women on board and in workforce, controversies |
| Directionality | Emissions, energy and controversies are **sign-inverted**, so a **higher OPS = better operational performance** |
| Meaning of a high GDS | Section 4.3, verbatim: *"A high GDS score thus indicates a firm whose sustainability reporting was better than its actual operational performance, whereas a low score indicates the reverse."* |
| Why not min-max | Right-skewed, heavy-tailed data. One outlier (Vedanta) would squash every other firm |

**Confirmed: higher GDS = larger disclosure-over-performance gap.** That makes "top decile" and "top quartile" mean the *highest* GDS values.

**Meaning and limitations to carry into every output:**
- GDS is **relative**. It ranks a firm against the other ~95 companies in that year. It is not an absolute amount of greenwashing.
- A high score can come from upbeat language, weak operations, or both. Vedanta's comes almost entirely from weak OPS (z(OPS) −3.65). Tata Steel's comes mostly from positive tone (z(LPS) +2.99).
- **Heavy industry dominates the top**, partly because GDS reflects how carbon-intensive an industry is. This overlaps with the transition-risk dimension (see issue 9 below).
- OPS rests on different fields for different firms, depending on what each one disclosed.
- GDS is a **screening signal, not proof of greenwashing or intent**.
- Market-reaction results: directionally negative, **statistically underpowered**, not significant.

---

## 5. Exact columns found in the canonical file

`PowerBI_data\GDS_scores.csv`: 193 rows × 11 columns

| Column | Type | Example | Notes |
|---|---|---|---|
| Company | text | `ABB India` | Short display names (`SBI`, `PNB`, `LTTS`, `BPCL`). Must be joined exactly, never fuzzy-matched |
| Year | text | `FY2022-23` | Only two values |
| LPS | decimal | 0.042811 | Raw FinBERT score |
| OPS | decimal | 0.783182 | Raw composite, higher = better |
| zLPS | decimal | 0.144983 | Within-year z |
| zOPS | decimal | 1.234276 | Within-year z |
| GDS | decimal | −1.089293 | = zLPS − zOPS (identity holds to 1e-6) |
| GDS_sector_adj | decimal | −0.559056 | GDS minus same-year sector mean (presentation only). Blank for Grasim (only firm in its sector) |
| Sector | text | `Infrastructure` | 15 sectors |
| Sector_size | int | 6 | |
| Peer_benchmarkable | bool | True | |

Also usable: `PowerBI_data\firm_financials.csv`, which has **real market capitalisation (INR)** for all 99 companies in both years. That gives a genuine `company_size` proxy, so no invented size variable is needed.

### Distribution (needed for thresholds later)

| Year | n | Mean | SD | Min | Median | P75 | P90 | P95 | Max |
|---|---|---|---|---|---|---|---|---|---|
| FY2022-23 | 94 | 0.00 | 1.46 | −2.67 | −0.39 | 1.07 | 2.13 | 2.55 | 4.51 |
| FY2023-24 | 99 | 0.00 | 1.46 | −2.58 | −0.31 | 0.90 | 1.94 | 2.70 | 4.62 |

### Sector composition (99 companies)

| Sector (dissertation label) | n | Companies |
|---|---|---|
| Auto | 9 | Ashok Leyland, Bajaj Auto, Bosch India, Eicher Motors, Escorts Kubota, Hero MotoCorp, Mahindra & Mahindra, Maruti Suzuki, TVS Motor |
| Banking | 10 | Axis, Bank of Baroda, Federal, HDFC Bank, ICICI Bank, IDFC First, IndusInd, Kotak Mahindra, PNB, SBI |
| Cement | 4 | ACC, Ambuja Cements, Shree Cement, UltraTech Cement |
| Consumer | 4 | Asian Paints, Havells, Pidilite, Titan |
| Diversified | 1 | Grasim Industries |
| Energy | 8 | Adani Enterprises, Adani Green, Coal India, NTPC, ONGC, Power Grid, Reliance Industries, Tata Power |
| FMCG | 10 | Britannia, Colgate India, Dabur, Emami, Godrej Consumer, HUL, ITC, Marico, Nestle India, Tata Consumer |
| Financial Services | 10 | Angel One, BSE, Bajaj Finance, Bajaj Finserv, CDSL, Cholamandalam, Muthoot, Paytm, PolicyBazaar, Shriram Finance |
| IT | 10 | Coforge, HCL Tech, Infosys, LTIMindtree, Mphasis, Oracle Financial, Persistent, TCS, Tech Mahindra, Wipro |
| Infrastructure | 6 | ABB India, Adani Ports, Cummins India, LTTS, Larsen & Toubro, Siemens India |
| Insurance | 4 | HDFC Life, ICICI Lombard, LIC, SBI Life |
| Metals & Mining | 8 | Hindalco, JSW Steel, Jindal Steel, NALCO, NMDC, SAIL, Tata Steel, Vedanta |
| Oil & Gas | 2 | BPCL, Indian Oil |
| Pharma | 10 | Alkem, Apollo Hospitals, Aurobindo, Biocon, Cipla, Divi's, Dr Reddy's, Lupin, Sun Pharma, Torrent |
| Telecom | 3 | Bharti Airtel, Indus Towers, Vodafone Idea |

### Data quality issues found

| # | Issue | Impact | Proposed handling |
|---|---|---|---|
| 1 | Four conflicting GDS versions in the folder (Section 0) | Wrong-file risk | Read only the canonical file, and record its file name and checksum in the README |
| 2 | 99 companies, not 100 (Tata Motors has no GDS) | Prompt says 100 | Use 99 and state why |
| 3 | 5 companies have FY2023-24 only (Godrej Consumer, ICICI Lombard, Nestle India, Oracle Financial, SBI) | 94 paired companies; YoY change possible for 94 only | Keep all 193 rows. Trend analysis on the 94 paired |
| 4 | Nestle India FY2023-24 covers a 15-month period (Jan 2023 to Mar 2024) | Comparability | Footnote |
| 5 | No `industry` column anywhere in the dissertation data | Prompt requires `industry` | Leave `industry` NULL **or** add a clearly labelled researcher sub-classification (see 8) |
| 6 | No `company_size` column | Prompt asks for it | Derive size bands from **real** market cap (INR, FY2023-24) |
| 7 | `GDS_sector_adj` blank for Grasim (2 rows) | Minor | Not needed for this project |
| 8 | Dissertation sector labels don't line up with the prompt's transition-risk list. "Energy" mixes coal (Coal India), thermal power (NTPC), oil and gas (ONGC, Reliance), renewables (Adani Green) and transmission (Power Grid). Chemicals and Media have no companies | Transition-risk mapping | **Decision needed** (card in thread) |
| 9 | High GDS and high transition risk are not independent. Heavy emitters score high on GDS partly *because* their OPS is low | Q5 "combined risk" overlap is partly mechanical | Disclose in limitations. Optionally show the sector-adjusted GDS alongside |
| 10 | Company names are short forms that differ from LPS and corpus names | Join errors | `company_id` assigned once, exact names kept, no fuzzy matching |
| 11 | Source currency is INR (market cap); the prompt wants GBP loans | Currency confusion | Keep market cap in INR. Synthetic loans in GBP, disclosed |

---

## 6. Data dictionary for the five core tables

### TABLE 1: `companies` (REAL, 99 rows)
| Column | Type | Source | Notes |
|---|---|---|---|
| company_id | VARCHAR(6), PK | Assigned | `C001` to `C099`, alphabetical, fixed once |
| company_name | VARCHAR(100), NOT NULL, UNIQUE | Canonical GDS file `Company` | Verbatim |
| sector | VARCHAR(40), NOT NULL | Canonical GDS file `Sector` | Dissertation label, verbatim |
| transition_sector | VARCHAR(40), NOT NULL, FK | Researcher mapping | Links to `sector_transition_risk` (pending your decision) |
| industry | VARCHAR(60), NULL | — | No real source. Left NULL unless we add a labelled researcher sub-classification |
| market_cap_inr | NUMERIC(20,2) | `firm_financials.csv` FY2023-24 | Real |
| company_size | VARCHAR(10) | Derived | `Large`/`Mid`/`Small` terciles of market cap within the sample (all are large caps in absolute terms, so the bands are relative) |

### TABLE 2: `gds_scores` (REAL, 193 rows)
| Column | Type | Notes |
|---|---|---|
| company_id | FK → companies | |
| fiscal_year | VARCHAR(9) | `FY2022-23` / `FY2023-24`. CHECK in those two |
| lps | NUMERIC(10,6) | Raw |
| ops | NUMERIC(10,6) | Raw, higher = better |
| z_lps, z_ops | NUMERIC(10,6) | Kept for transparency |
| gds | NUMERIC(10,6), NOT NULL | Verbatim |
| gds_rank_in_year | INT | Optional, computed in SQL rather than stored |
| PK | (company_id, fiscal_year) | Prevents duplicate company-years |

### TABLE 3: `sector_transition_risk` (RESEARCHER CLASSIFICATION)
| Column | Type | Notes |
|---|---|---|
| transition_sector | VARCHAR(40), PK | |
| transition_risk | VARCHAR(6), NOT NULL | CHECK in (`High`,`Medium`,`Low`) |
| risk_rationale | TEXT, NOT NULL | One or two sentences each |

Proposed mapping of the dissertation sectors (final list after your decision):
- **High:** Oil & Gas; Metals & Mining; Cement; Automobiles (ICE-heavy) = dissertation *Auto*; Grasim (*Diversified*: cement, chemicals, fibres); Energy firms that are coal, thermal or oil-based
- **Medium:** Industrials/Construction/Transport = dissertation *Infrastructure*; Consumer Goods = *FMCG* and *Consumer*
- **Low:** IT Services = *IT*; Financials = *Banking*, *Financial Services*, *Insurance*; Healthcare = *Pharma*; Telecom
- **Open question:** Adani Green (renewables) and Power Grid (transmission) sit in "Energy"

### TABLE 4: `banks` (SYNTHETIC, 3 rows)
| Column | Type | Notes |
|---|---|---|
| bank_id | VARCHAR(4), PK | `B01` to `B03` |
| bank_name | VARCHAR(30) | `Bank A`, `Bank B`, `Bank C` |
| bank_type | VARCHAR(30) | e.g. Universal / Commercial / Challenger (fictional) |
| headquarters | VARCHAR(40) | Fictional or generic city |
| data_status | VARCHAR(10) | Always `SYNTHETIC` |

### TABLE 5: `loans` (SYNTHETIC, ~1,500 rows)
| Column | Type | Notes |
|---|---|---|
| loan_id | VARCHAR(8), PK | `L00001` … |
| bank_id | FK → banks | |
| company_id | FK → companies | Only the 99 companies with GDS |
| loan_amount_gbp | NUMERIC(14,2) | CHECK > 0. Loosely scaled by real market-cap band plus noise |
| start_date / maturity_date | DATE | CHECK maturity > start |
| is_green_label | BOOLEAN | ~35%, assigned **independently of GDS** |
| base_rate_pct | NUMERIC(5,2) | Before discount (kept so the discount is auditable) |
| green_discount_bps | INT | 10 to 40 if green, otherwise 0 (CHECK) |
| interest_rate_pct | NUMERIC(5,2) | = base − bps/100 |
| internal_rating | VARCHAR(4) | Fictional scale |
| loan_status | VARCHAR(10) | Optional: Active/Matured |
| currency | CHAR(3) | `GBP` |

**Design note to settle in Phase 2:** each loan must link to *one* GDS year to avoid double-counting. Recommended rule: use the borrower's latest available GDS as at the loan's start date, falling back to FY2023-24 for portfolio-snapshot views.

**YoY change (Q9):** the raw difference GDS(FY24) − GDS(FY23) can be shown (its SD across the 94 paired firms is 0.87), but it will be labelled **"change in relative position within the cohort"**, with a percentile or rank change shown alongside. That follows the dissertation's own warning against comparing levels across years.

---

## 7. Files I need from you

None so far. Everything required was found in the folder. Specifically, the real tables will come from:
- `PowerBI_data\GDS_scores.csv` (canonical GDS, sector)
- `PowerBI_data\firm_financials.csv` (real market cap for size)
- `submitted dissertation\dissertation.pdf` (methodology reference only)

A dissertation summary isn't needed for the audit.

---

## 8. Your first practical task

1. Install Python, PostgreSQL with pgAdmin, and Power BI Desktop (Section 2).
2. Check each install by typing these in a terminal (PowerShell):
   - `python --version` (expect 3.11.x or 3.12.x)
   - `psql --version` (expect 16.x or 17.x; if "not recognised", add `C:\Program Files\PostgreSQL\<ver>\bin` to PATH)
   - Open Power BI Desktop once
3. Create the empty folder `<project folder>` with the subfolders in Section 3.
4. Answer the transition-risk decision card in the thread.

## 9. How I'll verify it's done

- You paste the three version outputs. Or, once you connect the new folder, I run them myself.
- I list the new folder and check the structure.
- I then run `build_real_tables.py`, which writes `companies.csv` (99 rows) and `gds_scores.csv` (193 rows), and validate them against the canonical file: same 193 GDS values to 6 dp, zero duplicates, zero orphan company_ids, Table 4.2 spot-checks. Only after that passes will I write `generate_loans.py`.
