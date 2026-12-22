-- =============================================================================
-- 03_borrower_ranking.sql   |   Rank borrowers by GDS
-- =============================================================================
-- DATA: companies and GDS are REAL (dissertation). No loans are used here.
--
-- BUSINESS QUESTION
--   Which companies have the biggest gap between disclosure tone and operational
--   performance, and where does each sit within its sector and the whole sample?
-- BUSINESS PURPOSE
--   Builds the borrower screening scale used by queries 04, 06, 09 and 10:
--   the "greenwashing decile" (10 = highest GDS) and the quartile (4 = highest).
--
-- DIRECTION (confirmed from the dissertation, Section 4.3)
--   HIGHER GDS = disclosure tone is better than operational performance = larger gap.
--   So the TOP decile / quartile means the HIGHEST scores.
--
-- LOGIC
--   RANK() OVER (PARTITION BY sector ORDER BY gds DESC)
--        rank 1 = highest GDS within the sector. Ties share a rank and the next rank is skipped.
--   DENSE_RANK() OVER (ORDER BY gds DESC)
--        overall position with no gaps after ties (shown beside RANK for comparison).
--   NTILE(10) OVER (ORDER BY gds)
--        splits all 99 companies into 10 equal-sized groups, lowest GDS first, so
--        decile 10 = the highest-GDS group. 99 does not divide by 10: the first 9
--        deciles get 10 companies and decile 10 gets 9. NTILE(4) is the same idea for quartiles.
--   WHY DECILES ARE OVER THE WHOLE SAMPLE: most sectors have 2 to 10 companies, too few
--   for a within-sector decile to mean anything. Rank within sector, decile across all 99.
--   Snapshot year: FY2023-24 (every company has it). Scores are within-year, so ranks are
--   compared inside a year, never across years.
--
-- EXPECTED OUTPUT COLUMNS (03a)
--   company_id, company_name, sector, transition_sector, transition_risk, gds,
--   rank_in_sector, sector_size, rank_overall, dense_rank_overall, gds_decile, gds_quartile
--
-- BUSINESS INTERPRETATION
--   The top decile is the shortlist of borrowers whose reporting most outruns their
--   measured operations. Heavy industry is expected to dominate the top, partly because
--   GDS reflects how carbon-intensive the industry is (dissertation Section 4.3).
--
-- RESULT (FY2023-24)
--   Decile 10 holds 9 companies with GDS 2.11 to 4.62: Vedanta, BPCL, Indus Towers, Tata Steel,
--   Jindal Steel, Tata Consumer, JSW Steel, Coal India, Indian Oil. 7 of the 9 are in High
--   transition-risk sectors, as the dissertation's note on heavy industry would lead us to expect.
--
-- LIMITATIONS
--   A high rank is a screening flag, not evidence of greenwashing or intent. Small sectors
--   (Oil & Gas has 2 companies, Diversified 1) give weak within-sector ranks.
-- =============================================================================

-- @result: 03a_borrower_ranking
SELECT c.company_id,
       c.company_name,
       c.sector,
       c.transition_sector,
       s.transition_risk,
       g.gds,
       RANK()       OVER (PARTITION BY c.sector ORDER BY g.gds DESC)  AS rank_in_sector,
       COUNT(*)     OVER (PARTITION BY c.sector)                      AS sector_size,
       RANK()       OVER (ORDER BY g.gds DESC)                        AS rank_overall,
       DENSE_RANK() OVER (ORDER BY g.gds DESC)                        AS dense_rank_overall,
       NTILE(10)    OVER (ORDER BY g.gds)                             AS gds_decile,     -- 10 = highest GDS
       NTILE(4)     OVER (ORDER BY g.gds)                             AS gds_quartile    -- 4 = highest GDS
FROM companies c
JOIN gds_scores g              ON g.company_id = c.company_id AND g.fiscal_year = 'FY2023-24'
JOIN sector_transition_risk s  ON s.transition_sector = c.transition_sector
ORDER BY rank_overall;

-- @result: 03b_decile_summary
WITH ranked AS (
    SELECT c.company_id, g.gds, NTILE(10) OVER (ORDER BY g.gds) AS gds_decile
    FROM companies c
    JOIN gds_scores g ON g.company_id = c.company_id AND g.fiscal_year = 'FY2023-24'
)
SELECT gds_decile,
       COUNT(*)                AS num_companies,
       ROUND(MIN(gds), 3)      AS min_gds,
       ROUND(MAX(gds), 3)      AS max_gds
FROM ranked
GROUP BY gds_decile
ORDER BY gds_decile DESC;
