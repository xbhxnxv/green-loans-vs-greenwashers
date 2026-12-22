-- =============================================================================
-- 07_gds_trend.sql   |   Year-on-year change in GDS
-- =============================================================================
-- DATA: GDS REAL (dissertation). Loans SYNTHETIC (only used in 07c).
--
-- BUSINESS QUESTION
--   Which companies moved up or down in GDS between FY2022-23 and FY2023-24?
-- BUSINESS PURPOSE
--   Monitoring: a borrower whose gap is widening deserves attention before it becomes a
--   problem; one whose gap is narrowing may be improving.
--
-- FORMULA
--   GDS change = current-year GDS - previous-year GDS    (computed with LAG())
--
-- HOW TO READ THE DIRECTION (very important)
--   GDS is standardised WITHIN each fiscal year, so a company's score is its position
--   relative to that year's other companies. The dissertation (Section 3.6) states that GDS
--   levels cannot be compared directly across years. So a change means "moved up or down
--   relative to peers", NOT "became X units more or less greenwashing in absolute terms".
--   A positive change = the disclosure-versus-performance gap widened relative to peers.
--   A negative change = it narrowed relative to peers.
--   To make this concrete we also show each firm's PERCENTILE POSITION in each year.
--
-- CLASSIFICATION (a modelling choice, not a standard)
--   change > +0.30 = 'Increasing',  change < -0.30 = 'Decreasing',  otherwise 'Relatively stable'.
--   The 0.30 band follows the practical-indifference band used in the dissertation dashboard
--   (differences under 0.3 are treated as not meaningful). With a standard deviation of
--   about 1.46 within each year, 0.30 is roughly a fifth of a standard deviation.
--
-- LOGIC
--   LAG(gds) OVER (PARTITION BY company_id ORDER BY fiscal_year)   previous year's value per company
--   PERCENT_RANK() OVER (PARTITION BY fiscal_year ORDER BY gds)     percentile position within the year
--   Only 94 companies have both years. The other 5 (FY2023-24 only) have no previous value
--   (LAG returns NULL) and are excluded from the change results.
--
-- EXPECTED OUTPUT COLUMNS
--   07a: company_name, sector, gds_fy2022_23, gds_fy2023_24, gds_change, percentile_fy2022_23,
--        percentile_fy2023_24, percentile_change, direction
--   07b: direction, num_companies, avg_change
--   07c: direction, green_exposure_gbp, pct_of_green_exposure_to_paired_companies
--
-- BUSINESS INTERPRETATION
--   Use 07a to build a watch list of 'Increasing' borrowers; 07c shows how much green
--   lending is connected to them.
--
-- RESULT (94 companies with both years)
--   33 Increasing, 34 Decreasing, 27 Relatively stable. Largest rises: Angel One (+2.38), Jindal Steel
--   (+2.29), Eicher Motors (+1.77). Largest falls: HCL Technologies (-1.97), Bharti Airtel (-1.47),
--   Lupin (-1.30). Green exposure by direction: Increasing GBP 1.40bn (31.8%), Decreasing GBP 1.89bn
--   (42.9%), Stable GBP 1.11bn (25.3%). Remember: these are moves relative to peers in each year.
--
-- LIMITATIONS
--   Two years only; no confidence intervals; the GDS has measurement error from text and
--   operational data. Change over two points is not a trend.
-- =============================================================================

-- @result: 07a_gds_trend
WITH scored AS (
    SELECT g.company_id, g.fiscal_year, g.gds,
           LAG(g.gds) OVER (PARTITION BY g.company_id ORDER BY g.fiscal_year)  AS prev_gds,
           ROUND(100 * PERCENT_RANK() OVER (PARTITION BY g.fiscal_year ORDER BY g.gds)::numeric, 1) AS pctl
    FROM gds_scores g
),
with_prev AS (
    SELECT s.*,
           LAG(s.pctl) OVER (PARTITION BY s.company_id ORDER BY s.fiscal_year) AS prev_pctl
    FROM scored s
)
SELECT c.company_name,
       c.sector,
       ROUND(w.prev_gds, 3)                         AS gds_fy2022_23,
       ROUND(w.gds, 3)                              AS gds_fy2023_24,
       ROUND(w.gds - w.prev_gds, 3)                 AS gds_change,
       w.prev_pctl                                  AS percentile_fy2022_23,
       w.pctl                                       AS percentile_fy2023_24,
       ROUND(w.pctl - w.prev_pctl, 1)               AS percentile_change,
       CASE WHEN w.gds - w.prev_gds >  0.30 THEN 'Increasing'
            WHEN w.gds - w.prev_gds < -0.30 THEN 'Decreasing'
            ELSE 'Relatively stable' END            AS direction
FROM with_prev w
JOIN companies c ON c.company_id = w.company_id
WHERE w.fiscal_year = 'FY2023-24' AND w.prev_gds IS NOT NULL
ORDER BY w.gds - w.prev_gds DESC;

-- @result: 07b_trend_summary
WITH ch AS (
    SELECT g.company_id, g.gds - LAG(g.gds) OVER (PARTITION BY g.company_id ORDER BY g.fiscal_year) AS chg, g.fiscal_year
    FROM gds_scores g
)
SELECT CASE WHEN chg >  0.30 THEN 'Increasing' WHEN chg < -0.30 THEN 'Decreasing' ELSE 'Relatively stable' END AS direction,
       COUNT(*)                AS num_companies,
       ROUND(AVG(chg), 3)      AS avg_change
FROM ch
WHERE fiscal_year = 'FY2023-24' AND chg IS NOT NULL
GROUP BY 1
ORDER BY 1;

-- @result: 07c_green_exposure_by_trend
WITH ch AS (
    SELECT g.company_id, g.gds - LAG(g.gds) OVER (PARTITION BY g.company_id ORDER BY g.fiscal_year) AS chg, g.fiscal_year
    FROM gds_scores g
),
dir AS (
    SELECT company_id,
           CASE WHEN chg >  0.30 THEN 'Increasing' WHEN chg < -0.30 THEN 'Decreasing' ELSE 'Relatively stable' END AS direction
    FROM ch WHERE fiscal_year = 'FY2023-24' AND chg IS NOT NULL
)
SELECT d.direction,
       COUNT(DISTINCT d.company_id)                                              AS num_companies_with_green_loans,
       SUM(l.loan_amount_gbp)                                                    AS green_exposure_gbp,
       ROUND(100.0 * SUM(l.loan_amount_gbp) / SUM(SUM(l.loan_amount_gbp)) OVER (), 2) AS pct_of_green_exposure_to_paired_companies
FROM loans l
JOIN dir d ON d.company_id = l.company_id
WHERE l.is_green_label
GROUP BY d.direction
ORDER BY d.direction;
