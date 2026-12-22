-- =============================================================================
-- schema.sql   |   Green Loans vs Greenwashers   |   PostgreSQL 14+
-- =============================================================================
-- Creates the five core tables and the rules (constraints) that protect them.
--
-- DATA STATUS OF EACH TABLE
--   sector_transition_risk  RESEARCHER CLASSIFICATION (simplified, not official)
--   companies               REAL  (NIFTY 100 research sample, from the dissertation)
--   gds_scores              REAL  (original dissertation scores, never recalculated)
--   banks                   SYNTHETIC (fictional banks)
--   loans                   SYNTHETIC (fictional loans)
--
-- HOW THE TABLES RELATE ("crow's foot" in words)
--   sector_transition_risk 1 ---< companies    one transition sector has many companies
--   companies              1 ---< gds_scores   one company has up to 2 yearly GDS rows
--   companies              1 ---< loans        one company can have many loans
--   banks                  1 ---< loans        one bank has many loans
--
-- WARNING: the DROP statements below delete the tables and everything in them.
-- That is what we want when rebuilding from scratch. Never run them on a
-- database that holds anything you need to keep.
-- =============================================================================

DROP TABLE IF EXISTS loans                  CASCADE;
DROP TABLE IF EXISTS gds_scores             CASCADE;
DROP TABLE IF EXISTS companies              CASCADE;
DROP TABLE IF EXISTS banks                  CASCADE;
DROP TABLE IF EXISTS sector_transition_risk CASCADE;

-- -----------------------------------------------------------------------------
-- TABLE 3: sector_transition_risk  (created first because companies point to it)
-- One row per transition sector with a High / Medium / Low rating and the reason.
-- -----------------------------------------------------------------------------
CREATE TABLE sector_transition_risk (
    transition_sector  VARCHAR(40)  PRIMARY KEY,                       -- e.g. 'Cement'
    transition_risk    VARCHAR(6)   NOT NULL
                       CHECK (transition_risk IN ('High', 'Medium', 'Low')),
    risk_rationale     TEXT         NOT NULL,                          -- why this rating
    data_status        VARCHAR(30)  NOT NULL DEFAULT 'RESEARCHER_CLASSIFICATION'
);
COMMENT ON TABLE sector_transition_risk IS
  'RESEARCHER CLASSIFICATION. Simplified analytical categories. Not an official regulatory taxonomy or climate-risk model.';

-- -----------------------------------------------------------------------------
-- TABLE 1: companies   (REAL)
-- One row per borrower in the dissertation sample.
-- -----------------------------------------------------------------------------
CREATE TABLE companies (
    company_id         VARCHAR(6)    PRIMARY KEY,                      -- 'C001' ... 'C099'
    company_name       VARCHAR(100)  NOT NULL UNIQUE,                  -- as written in the dissertation
    sector             VARCHAR(40)   NOT NULL,                         -- dissertation's own sector label
    transition_sector  VARCHAR(40)   NOT NULL
                       REFERENCES sector_transition_risk (transition_sector),
    industry           VARCHAR(60),                                    -- no source in the dissertation: left NULL on purpose
    market_cap_inr     NUMERIC(20,2) CHECK (market_cap_inr > 0),       -- REAL market cap, Indian rupees
    company_size       VARCHAR(6)    CHECK (company_size IN ('Small', 'Mid', 'Large')),
    data_status        VARCHAR(10)   NOT NULL DEFAULT 'REAL'
);
COMMENT ON TABLE companies IS
  'REAL. NIFTY 100 research sample (99 companies with a GDS score). market_cap_inr is in INR, the research currency.';

-- -----------------------------------------------------------------------------
-- TABLE 2: gds_scores   (REAL)
-- One row per company per fiscal year. Values are exactly as in the dissertation.
--   gds = z(LPS) - z(OPS), standardised within each fiscal year.
--   HIGHER gds = disclosure tone is better than operational performance.
-- -----------------------------------------------------------------------------
CREATE TABLE gds_scores (
    company_id   VARCHAR(6)    NOT NULL REFERENCES companies (company_id),
    fiscal_year  VARCHAR(9)    NOT NULL CHECK (fiscal_year IN ('FY2022-23', 'FY2023-24')),
    lps          NUMERIC(10,6) NOT NULL,   -- Linguistic Positivity Score (raw FinBERT)
    ops          NUMERIC(10,6) NOT NULL,   -- Operational Performance Score (raw, higher = better)
    z_lps        NUMERIC(10,6) NOT NULL,   -- within-year z-score of LPS
    z_ops        NUMERIC(10,6) NOT NULL,   -- within-year z-score of OPS
    gds          NUMERIC(10,6) NOT NULL,   -- Greenwashing Divergence Score
    PRIMARY KEY (company_id, fiscal_year), -- a company can have only ONE row per year
    -- Safety net: the stored GDS must equal z_lps - z_ops (source rounding is 1e-6).
    CONSTRAINT gds_equals_zlps_minus_zops CHECK (ABS(gds - (z_lps - z_ops)) < 0.00001)
);
COMMENT ON TABLE gds_scores IS
  'REAL. Original dissertation scores, copied verbatim. GDS is a relative, within-year screening signal, not proof of greenwashing.';

-- -----------------------------------------------------------------------------
-- TABLE 4: banks   (SYNTHETIC)
-- -----------------------------------------------------------------------------
CREATE TABLE banks (
    bank_id        VARCHAR(4)   PRIMARY KEY,                           -- 'B01' ...
    bank_name      VARCHAR(30)  NOT NULL UNIQUE,                       -- 'Bank A' ...
    bank_type      VARCHAR(60)  NOT NULL,
    headquarters   VARCHAR(40)  NOT NULL,                              -- invented place name
    data_status    VARCHAR(10)  NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_status = 'SYNTHETIC')
);
COMMENT ON TABLE banks IS 'SYNTHETIC. Fictional banks. They do not exist.';

-- -----------------------------------------------------------------------------
-- TABLE 5: loans   (SYNTHETIC)
-- Only keys to the bank and the company are stored here. Names, sectors and GDS
-- are looked up with JOINs, never copied into this table.
-- -----------------------------------------------------------------------------
CREATE TABLE loans (
    loan_id             VARCHAR(8)    PRIMARY KEY,                     -- 'L00001' ...
    bank_id             VARCHAR(4)    NOT NULL REFERENCES banks (bank_id),
    company_id          VARCHAR(6)    NOT NULL REFERENCES companies (company_id),
    loan_amount_gbp     NUMERIC(14,2) NOT NULL CHECK (loan_amount_gbp > 0),
    currency            CHAR(3)       NOT NULL DEFAULT 'GBP' CHECK (currency = 'GBP'),
    start_date          DATE          NOT NULL,
    maturity_date       DATE          NOT NULL,
    loan_purpose        VARCHAR(60)   NOT NULL,
    repayment_type      VARCHAR(12)   NOT NULL CHECK (repayment_type IN ('Amortising', 'Bullet')),
    is_green_label      BOOLEAN       NOT NULL,
    base_rate_pct       NUMERIC(5,2)  NOT NULL CHECK (base_rate_pct > 0),   -- rate BEFORE the green discount
    green_discount_bps  INTEGER       NOT NULL CHECK (green_discount_bps BETWEEN 0 AND 100),
    interest_rate_pct   NUMERIC(5,2)  NOT NULL CHECK (interest_rate_pct > 0), -- rate AFTER the discount
    internal_rating     VARCHAR(2)    NOT NULL CHECK (internal_rating IN ('R1','R2','R3','R4','R5','R6')),
    data_status         VARCHAR(10)   NOT NULL DEFAULT 'SYNTHETIC' CHECK (data_status = 'SYNTHETIC'),
    CONSTRAINT maturity_after_start CHECK (maturity_date > start_date)
    -- The finer business rules (green discount 10-40 bps, non-green = 0, rate arithmetic)
    -- are tested in 00_data_quality.sql so a violation is REPORTED, not just rejected.
);
COMMENT ON TABLE loans IS
  'SYNTHETIC. Fictional loan book (GBP). Not real bank lending. Green discounts are hypothetical assumptions.';

-- Indexes make the joins and GROUP BYs in later queries faster.
CREATE INDEX idx_loans_bank    ON loans (bank_id);
CREATE INDEX idx_loans_company ON loans (company_id);
CREATE INDEX idx_companies_ts  ON companies (transition_sector);
