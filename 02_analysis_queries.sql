-- ============================================================
-- PROJECT: Smart Discounting: When Does It Work and When Does It Hurt?
-- FILE:    02_analysis_queries.sql
-- TOOL:    Google BigQuery
--
-- BEFORE YOU RUN: check the project and dataset names.
-- Dataset names cannot contain "-". Change every
-- `superstore-499203.superstore.` below if yours is different.
--
-- Run the queries one at a time, then save each result
-- (Save results -> CSV, or connect Tableau to it).
-- ============================================================


-- ============================================================
-- PART A: DATA CHECKS AND FINAL TABLE
-- ============================================================

-- A1. Data check: row count, NULLs, discount range
-- Purpose: prove the data is clean before the analysis
SELECT
    COUNT(*)                                    AS total_rows,
    COUNTIF(`Order Date` IS NULL)               AS null_order_date,
    COUNTIF(Sales IS NULL)                      AS null_sales,
    COUNTIF(Profit IS NULL)                     AS null_profit,
    COUNTIF(Discount IS NULL)                   AS null_discount,
    COUNTIF(Discount < 0 OR Discount > 1)       AS discount_out_of_range,
    MIN(Discount)                               AS min_discount,
    MAX(Discount)                               AS max_discount
FROM `superstore-499203.superstore.sample_superstore_clean`;


-- A2. Duplicate check (same order, product and values, ignoring Row ID)
SELECT
    `Order ID`, `Product ID`, Sales, Quantity, Discount, Profit,
    COUNT(*) AS copies
FROM `superstore-499203.superstore.sample_superstore_clean`
GROUP BY `Order ID`, `Product ID`, Sales, Quantity, Discount, Profit
HAVING COUNT(*) > 1;


-- A3. Final table: store Order Date as a real DATE and drop the duplicate
-- After this, no query needs CAST(... AS DATE) any more.
-- ROW_NUMBER() numbers identical rows 1, 2, 3 and keeping only 1 removes copies.
-- (A2 found 1 duplicate: order US-2014-150119, product FUR-CH-10002965.)
CREATE OR REPLACE TABLE `superstore-499203.superstore.superstore_final` AS
SELECT
    * REPLACE (CAST(`Order Date` AS DATE) AS `Order Date`)
FROM `superstore-499203.superstore.sample_superstore_clean`
WHERE TRUE
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY `Order ID`, `Product ID`, Sales, Quantity, Discount, Profit
    ORDER BY `Row ID`
) = 1;


-- ============================================================
-- PART B: KPI TILES (top of dashboard)
-- ============================================================

-- B1. KPIs: all measured numbers, no typed-in conclusions
-- Used in: KPI tiles
SELECT
    ROUND(SUM(Sales), 0)                                         AS total_sales,
    ROUND(SUM(Profit), 0)                                        AS total_profit,
    ROUND(SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100, 1)         AS profit_margin_pct,
    ROUND(AVG(Discount) * 100, 1)                                AS avg_discount_pct,
    ROUND(SAFE_DIVIDE(COUNTIF(Discount > 0.20), COUNT(*)) * 100, 1)
                                                                 AS pct_lines_above_20_discount,
    ROUND(SUM(IF(Discount > 0.20, Profit, 0)), 0)                AS profit_from_lines_above_20,
    ROUND(SAFE_DIVIDE(COUNTIF(Profit < 0), COUNT(*)) * 100, 1)   AS pct_loss_making_lines
FROM `superstore-499203.superstore.superstore_final`;


-- ============================================================
-- PART C: MONTHS (Q1 sweet spot months, Q2 danger zone months)
-- Rule: "high discount" = month's avg discount above the 12-month average
--       "high profit"   = month's margin above the 12-month average
--   Sweet spot  = high discount AND high margin
--   Danger zone = high discount AND low margin
-- ============================================================

-- C1. Month summary with the rule applied
-- Used in: answer to Q1 and Q2 (table or highlight table)
WITH monthly AS (
    SELECT
        EXTRACT(MONTH FROM `Order Date`)                     AS month_number,
        FORMAT_DATE('%B', `Order Date`)                      AS month_name,
        AVG(Discount) * 100                                  AS avg_discount_pct,
        SUM(Profit)                                          AS total_profit,
        SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100           AS profit_margin_pct,
        SAFE_DIVIDE(SUM(IF(Discount > 0, Sales, 0)), SUM(Sales)) * 100
                                                             AS pct_sales_discounted,
        COUNT(*)                                             AS order_lines
    FROM `superstore-499203.superstore.superstore_final`
    GROUP BY month_number, month_name
)
SELECT
    month_number,
    month_name,
    ROUND(avg_discount_pct, 2)                               AS avg_discount_pct,
    ROUND(total_profit, 0)                                   AS total_profit,
    ROUND(profit_margin_pct, 2)                              AS profit_margin_pct,
    ROUND(pct_sales_discounted, 1)                           AS pct_sales_discounted,
    order_lines,
    RANK() OVER (ORDER BY profit_margin_pct DESC)            AS margin_rank,
    CASE
        WHEN avg_discount_pct >  AVG(avg_discount_pct) OVER ()
         AND profit_margin_pct >= AVG(profit_margin_pct) OVER () THEN 'Sweet spot'
        WHEN avg_discount_pct >  AVG(avg_discount_pct) OVER ()
         AND profit_margin_pct <  AVG(profit_margin_pct) OVER () THEN 'Danger zone'
        WHEN profit_margin_pct >= AVG(profit_margin_pct) OVER () THEN 'Profitable without heavy discount'
        ELSE 'Low demand month'
    END                                                      AS month_type
FROM monthly
ORDER BY month_number;


-- C2. Month x discount range (3 groups only, so groups are not too small)
-- Used in: Monthly heatmap (months across, discount group down, colour = margin)
SELECT
    EXTRACT(MONTH FROM `Order Date`)                         AS month_number,
    FORMAT_DATE('%B', `Order Date`)                          AS month_name,
    CASE
        WHEN Discount = 0     THEN '1. No discount'
        WHEN Discount <= 0.20 THEN '2. Up to 20%'
        ELSE                       '3. Above 20%'
    END                                                      AS discount_group,
    ROUND(SUM(Sales), 0)                                     AS total_sales,
    ROUND(SUM(Profit), 0)                                    AS total_profit,
    ROUND(SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100, 2)     AS profit_margin_pct,
    COUNT(*)                                                 AS order_lines
FROM `superstore-499203.superstore.superstore_final`
GROUP BY month_number, month_name, discount_group
ORDER BY month_number, discount_group;


-- C3. Does the month pattern repeat every year?
-- Used in: checking that C1 is not driven by one unusual year
WITH year_month AS (
    SELECT
        EXTRACT(YEAR FROM `Order Date`)                      AS order_year,
        EXTRACT(MONTH FROM `Order Date`)                     AS month_number,
        FORMAT_DATE('%B', `Order Date`)                      AS month_name,
        SUM(Profit)                                          AS total_profit,
        SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100           AS profit_margin_pct,
        AVG(Discount) * 100                                  AS avg_discount_pct
    FROM `superstore-499203.superstore.superstore_final`
    GROUP BY order_year, month_number, month_name
)
SELECT
    order_year,
    month_number,
    month_name,
    ROUND(total_profit, 0)                                   AS total_profit,
    ROUND(profit_margin_pct, 2)                              AS profit_margin_pct,
    ROUND(avg_discount_pct, 2)                               AS avg_discount_pct,
    RANK() OVER (PARTITION BY order_year ORDER BY total_profit DESC)
                                                             AS profit_rank_in_year,
    RANK() OVER (PARTITION BY order_year ORDER BY profit_margin_pct DESC)
                                                             AS margin_rank_in_year
FROM year_month
ORDER BY order_year, month_number;


-- ============================================================
-- PART D: CATEGORIES (Q3 never discount, Q4 benefits most)
-- Rule: "benefits most" = keeps the highest margin when discounted
--       "never discount" = margin turns negative once discounted
-- ============================================================

-- D1. Category x discount range
-- Used in: Category heatmap (category down, range across, colour = margin)
SELECT
    Category,
    CASE
        WHEN Discount = 0     THEN '1. 0%'
        WHEN Discount <= 0.10 THEN '2. 1-10%'
        WHEN Discount <= 0.20 THEN '3. 11-20%'
        WHEN Discount <= 0.30 THEN '4. 21-30%'
        WHEN Discount <= 0.40 THEN '5. 31-40%'
        WHEN Discount <= 0.50 THEN '6. 41-50%'
        ELSE                       '7. Above 50%'
    END                                                      AS discount_range,
    ROUND(SUM(Sales), 0)                                     AS total_sales,
    ROUND(SUM(Profit), 0)                                    AS total_profit,
    ROUND(SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100, 2)     AS profit_margin_pct,
    COUNT(*)                                                 AS order_lines
FROM `superstore-499203.superstore.superstore_final`
GROUP BY Category, discount_range
ORDER BY Category, discount_range;


-- D2. Category summary: answers Q3 and Q4 directly
-- Used in: answer to Q3 and Q4
SELECT
    Category,
    ROUND(AVG(Discount) * 100, 2)                            AS avg_discount_pct,
    ROUND(SAFE_DIVIDE(SUM(IF(Discount = 0, Profit, 0)),
                      SUM(IF(Discount = 0, Sales,  0))) * 100, 2)
                                                             AS margin_no_discount,
    ROUND(SAFE_DIVIDE(SUM(IF(Discount > 0 AND Discount <= 0.20, Profit, 0)),
                      SUM(IF(Discount > 0 AND Discount <= 0.20, Sales,  0))) * 100, 2)
                                                             AS margin_up_to_20,
    ROUND(SAFE_DIVIDE(SUM(IF(Discount > 0.20, Profit, 0)),
                      SUM(IF(Discount > 0.20, Sales,  0))) * 100, 2)
                                                             AS margin_above_20,
    ROUND(SAFE_DIVIDE(COUNTIF(Discount > 0 AND Profit < 0),
                      COUNTIF(Discount > 0)) * 100, 1)       AS pct_discounted_lines_losing,
    ROUND(SUM(Profit), 0)                                    AS total_profit,
    COUNT(*)                                                 AS order_lines
FROM `superstore-499203.superstore.superstore_final`
GROUP BY Category
ORDER BY margin_up_to_20 DESC;


-- D3. Sub-category summary: finds exactly which products lose money
-- Used in: Sub-category bar chart, and the "never discount" recommendation
-- The advice is based on SMALL discounts (up to 20%), so that a few
-- 70-80% discounts do not make a profitable product look bad.
WITH sub AS (
    SELECT
        Category,
        `Sub-Category`                                       AS sub_category,
        AVG(Discount) * 100                                  AS avg_discount_pct,
        SAFE_DIVIDE(SUM(IF(Discount = 0, Profit, 0)),
                    SUM(IF(Discount = 0, Sales,  0))) * 100  AS margin_no_discount,
        SAFE_DIVIDE(SUM(IF(Discount > 0 AND Discount <= 0.20, Profit, 0)),
                    SUM(IF(Discount > 0 AND Discount <= 0.20, Sales,  0))) * 100
                                                             AS margin_up_to_20,
        SAFE_DIVIDE(SUM(IF(Discount > 0.20, Profit, 0)),
                    SUM(IF(Discount > 0.20, Sales,  0))) * 100
                                                             AS margin_above_20,
        COUNTIF(Discount > 0 AND Discount <= 0.20)           AS lines_up_to_20,
        COUNTIF(Discount > 0.20)                             AS lines_above_20,
        SUM(IF(Discount > 0.20, Profit, 0))                  AS profit_above_20,
        SUM(Profit)                                          AS total_profit,
        COUNT(*)                                             AS order_lines
    FROM `superstore-499203.superstore.superstore_final`
    GROUP BY Category, sub_category
)
SELECT
    Category,
    sub_category,
    ROUND(avg_discount_pct, 2)                               AS avg_discount_pct,
    ROUND(margin_no_discount, 2)                             AS margin_no_discount,
    ROUND(margin_up_to_20, 2)                                AS margin_up_to_20,
    ROUND(margin_above_20, 2)                                AS margin_above_20,
    lines_up_to_20,
    lines_above_20,
    ROUND(profit_above_20, 0)                                AS profit_above_20,
    ROUND(total_profit, 0)                                   AS total_profit,
    order_lines,
    CASE
        WHEN margin_up_to_20 IS NULL THEN 'No small discounts given'
        WHEN margin_up_to_20 < 0     THEN 'Do not discount'
        WHEN margin_up_to_20 < 10    THEN 'Small discounts only, with care'
        ELSE 'Discount up to 20% works'
    END                                                      AS discount_advice
FROM sub
ORDER BY margin_up_to_20;


-- ============================================================
-- PART E: QUARTERS (Q5 is Q4 driven by discount or demand?)
-- Rule: Q4 is demand-driven if it has clearly more orders than
--       other quarters while its avg discount is about the same
-- ============================================================

-- E1. Quarter summary compared with the average quarter
-- Used in: Quarterly chart (bars = orders, line = avg discount) and Q5 answer
WITH quarterly AS (
    SELECT
        EXTRACT(QUARTER FROM `Order Date`)                   AS quarter,
        COUNT(DISTINCT `Order ID`)                           AS total_orders,
        SUM(Quantity)                                        AS total_quantity,
        SUM(Sales)                                           AS total_sales,
        SUM(Profit)                                          AS total_profit,
        AVG(Discount) * 100                                  AS avg_discount_pct,
        SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100           AS profit_margin_pct
    FROM `superstore-499203.superstore.superstore_final`
    GROUP BY quarter
)
SELECT
    CONCAT('Q', CAST(quarter AS STRING))                     AS quarter_name,
    total_orders,
    total_quantity,
    ROUND(total_sales, 0)                                    AS total_sales,
    ROUND(total_profit, 0)                                   AS total_profit,
    ROUND(avg_discount_pct, 2)                               AS avg_discount_pct,
    ROUND(profit_margin_pct, 2)                              AS profit_margin_pct,
    ROUND((total_orders / AVG(total_orders) OVER () - 1) * 100, 1)
                                                             AS orders_vs_avg_quarter_pct,
    ROUND(avg_discount_pct - AVG(avg_discount_pct) OVER (), 2)
                                                             AS discount_vs_avg_quarter_pts
FROM quarterly
ORDER BY quarter;


-- E2. Year x quarter: is Q4 the strongest every year?
-- Used in: checking that E1 holds in each year
WITH year_quarter AS (
    SELECT
        EXTRACT(YEAR FROM `Order Date`)                      AS order_year,
        EXTRACT(QUARTER FROM `Order Date`)                   AS quarter,
        COUNT(DISTINCT `Order ID`)                           AS total_orders,
        SUM(Quantity)                                        AS total_quantity,
        SUM(Sales)                                           AS total_sales,
        SUM(Profit)                                          AS total_profit,
        AVG(Discount) * 100                                  AS avg_discount_pct,
        SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100           AS profit_margin_pct
    FROM `superstore-499203.superstore.superstore_final`
    GROUP BY order_year, quarter
)
SELECT
    order_year,
    CONCAT('Q', CAST(quarter AS STRING))                     AS quarter_name,
    total_orders,
    total_quantity,
    ROUND(total_sales, 0)                                    AS total_sales,
    ROUND(total_profit, 0)                                   AS total_profit,
    ROUND(avg_discount_pct, 2)                               AS avg_discount_pct,
    ROUND(profit_margin_pct, 2)                              AS profit_margin_pct,
    RANK() OVER (PARTITION BY order_year ORDER BY total_orders DESC)
                                                             AS orders_rank_in_year
FROM year_quarter
ORDER BY order_year, quarter;


-- E3. Quarter x discount group: which quarters still profit when discounting?
-- Used in: "which quarters benefit from discounting" (Seasonal objective)
SELECT
    CONCAT('Q', CAST(EXTRACT(QUARTER FROM `Order Date`) AS STRING))
                                                             AS quarter_name,
    CASE
        WHEN Discount = 0     THEN '1. No discount'
        WHEN Discount <= 0.20 THEN '2. Up to 20%'
        ELSE                       '3. Above 20%'
    END                                                      AS discount_group,
    ROUND(SUM(Sales), 0)                                     AS total_sales,
    ROUND(SUM(Profit), 0)                                    AS total_profit,
    ROUND(SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100, 2)     AS profit_margin_pct,
    COUNT(*)                                                 AS order_lines
FROM `superstore-499203.superstore.superstore_final`
GROUP BY quarter_name, discount_group
ORDER BY quarter_name, discount_group;


-- ============================================================
-- PART F: DISCOUNT THRESHOLD (Q6 safe discount limit)
-- ============================================================

-- F1. Discount range: margin and share of loss-making lines
-- Used in: Discount Threshold chart (bars = margin %, tooltip = loss %)
SELECT
    CASE
        WHEN Discount = 0     THEN '1. 0%'
        WHEN Discount <= 0.10 THEN '2. 1-10%'
        WHEN Discount <= 0.20 THEN '3. 11-20%'
        WHEN Discount <= 0.30 THEN '4. 21-30%'
        WHEN Discount <= 0.40 THEN '5. 31-40%'
        WHEN Discount <= 0.50 THEN '6. 41-50%'
        ELSE                       '7. Above 50%'
    END                                                      AS discount_range,
    ROUND(AVG(Discount) * 100, 1)                            AS avg_discount_pct,
    ROUND(SUM(Sales), 0)                                     AS total_sales,
    ROUND(SUM(Profit), 0)                                    AS total_profit,
    ROUND(AVG(Profit), 2)                                    AS avg_profit_per_line,
    ROUND(SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100, 2)     AS profit_margin_pct,
    COUNT(*)                                                 AS order_lines,
    COUNTIF(Profit < 0)                                      AS loss_making_lines,
    ROUND(SAFE_DIVIDE(COUNTIF(Profit < 0), COUNT(*)) * 100, 1)
                                                             AS loss_line_pct
FROM `superstore-499203.superstore.superstore_final`
GROUP BY discount_range
ORDER BY discount_range;


-- F2. Each exact discount value: where does margin first go negative?
-- Used in: pinpointing the break-even discount (supports the 20% cap)
SELECT
    ROUND(Discount * 100, 0)                                 AS discount_pct,
    COUNT(*)                                                 AS order_lines,
    ROUND(SUM(Profit), 0)                                    AS total_profit,
    ROUND(SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100, 2)     AS profit_margin_pct
FROM `superstore-499203.superstore.superstore_final`
GROUP BY discount_pct
ORDER BY discount_pct;


-- ============================================================
-- PART G: REGIONS (Q7 which region responds best to discounting)
-- Rule: "responds best" = highest margin at the same discount level,
--       i.e. the smallest margin drop once a discount is given
-- ============================================================

-- G1. Region x discount range
-- Used in: Regional heatmap (region down, range across, colour = margin)
SELECT
    Region,
    CASE
        WHEN Discount = 0     THEN '1. 0%'
        WHEN Discount <= 0.10 THEN '2. 1-10%'
        WHEN Discount <= 0.20 THEN '3. 11-20%'
        WHEN Discount <= 0.30 THEN '4. 21-30%'
        WHEN Discount <= 0.40 THEN '5. 31-40%'
        WHEN Discount <= 0.50 THEN '6. 41-50%'
        ELSE                       '7. Above 50%'
    END                                                      AS discount_range,
    ROUND(SUM(Sales), 0)                                     AS total_sales,
    ROUND(SUM(Profit), 0)                                    AS total_profit,
    ROUND(SAFE_DIVIDE(SUM(Profit), SUM(Sales)) * 100, 2)     AS profit_margin_pct,
    COUNT(*)                                                 AS order_lines
FROM `superstore-499203.superstore.superstore_final`
GROUP BY Region, discount_range
ORDER BY Region, discount_range;


-- G2. Region summary: answers Q7 directly
-- Used in: answer to Q7
WITH regional AS (
    SELECT
        Region,
        AVG(Discount) * 100                                  AS avg_discount_pct,
        SAFE_DIVIDE(SUM(IF(Discount = 0, Profit, 0)),
                    SUM(IF(Discount = 0, Sales,  0))) * 100  AS margin_no_discount,
        SAFE_DIVIDE(SUM(IF(Discount > 0 AND Discount <= 0.20, Profit, 0)),
                    SUM(IF(Discount > 0 AND Discount <= 0.20, Sales,  0))) * 100
                                                             AS margin_up_to_20,
        SAFE_DIVIDE(SUM(IF(Discount > 0.20, Profit, 0)),
                    SUM(IF(Discount > 0.20, Sales,  0))) * 100
                                                             AS margin_above_20,
        SAFE_DIVIDE(COUNTIF(Discount > 0.20), COUNT(*)) * 100
                                                             AS pct_lines_above_20,
        SUM(Profit)                                          AS total_profit,
        COUNT(*)                                             AS order_lines
    FROM `superstore-499203.superstore.superstore_final`
    GROUP BY Region
)
SELECT
    Region,
    ROUND(avg_discount_pct, 2)                               AS avg_discount_pct,
    ROUND(margin_no_discount, 2)                             AS margin_no_discount,
    ROUND(margin_up_to_20, 2)                                AS margin_up_to_20,
    ROUND(margin_above_20, 2)                                AS margin_above_20,
    ROUND(margin_no_discount - margin_up_to_20, 2)           AS margin_drop_when_discounted,
    ROUND(pct_lines_above_20, 1)                             AS pct_lines_above_20,
    ROUND(total_profit, 0)                                   AS total_profit,
    order_lines,
    RANK() OVER (ORDER BY margin_up_to_20 DESC)              AS responds_best_rank
FROM regional
ORDER BY responds_best_rank;