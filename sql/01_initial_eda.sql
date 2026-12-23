/* =====================================================================
   ZEPTO INVENTORY ANALYSIS | MySQL 8.0
   FILE  : 01_initial_eda.sql
   STEP  : INITIAL EDA (Exploratory Data Analysis) on the RAW table
   ---------------------------------------------------------------------
   GOAL  : Understand the raw data and FIND PROBLEMS before cleaning.
   This file uses SELECT queries only; it does not change the raw data.

   WHAT WE CHECK
   A. Shape of data        (rows, columns, data types)
   B. Missing / blank values
   C. Basic statistics
   D. Invalid values       (zero price, zero weight, etc.)
   E. Logic checks         (discount math, stock flag)
   F. Text problems        (extra spaces, quotes, hidden NBSP)
   G. Duplicate rows
   H. Category problem
   I. Unit problem         (price is in paise, not rupees)

   NOTE
   The DISTINCT name counts in A4/A5 assume the table collation created
   by 00_setup_and_import.sql (utf8mb4_0900_ai_ci).
   ===================================================================== */

USE zepto_project;

-- =====================================================================
-- A. SHAPE OF DATA
-- =====================================================================

-- A1. Look at the first 10 rows
SELECT *
FROM zepto_inventory_raw
ORDER BY row_id
LIMIT 10;

-- A2. Column names and data types
DESCRIBE zepto_inventory_raw;

-- A3. Total number of rows (expected: 3,732)
SELECT COUNT(*) AS total_rows
FROM zepto_inventory_raw;

-- A4. Number of unique categories and unique product names
-- Under utf8mb4_0900_ai_ci, normal text comparison ignores case/accents.
SELECT
       COUNT(DISTINCT Category)    AS unique_categories,
       COUNT(DISTINCT name)        AS unique_names_ignoring_case_and_accent,
       COUNT(DISTINCT TRIM(name))  AS unique_names_after_trim
FROM zepto_inventory_raw;

-- A5. Compare exact names with collation-aware names.
-- BINARY comparison is case-sensitive and accent-sensitive.
SELECT
    COUNT(DISTINCT CAST(name AS BINARY)) AS exact_unique_names, -- expected: 1,681
    COUNT(DISTINCT name) AS ignoring_case_and_accent,           -- expected: 1,676
    COUNT(DISTINCT TRIM(name)) AS also_ignoring_end_spaces      -- expected: 1,669
FROM zepto_inventory_raw;

-- =====================================================================
-- B. MISSING / BLANK VALUES
-- =====================================================================

-- B1. Count NULLs and blanks in every column
SELECT
    SUM(Category               IS NULL OR TRIM(Category) = '')   AS missing_category,
    SUM(name                   IS NULL OR TRIM(name) = '')       AS missing_name,
    SUM(mrp                    IS NULL)                          AS missing_mrp,
    SUM(discountPercent        IS NULL)                          AS missing_discount,
    SUM(availableQuantity      IS NULL)                          AS missing_available_qty,
    SUM(discountedSellingPrice IS NULL)                          AS missing_selling_price,
    SUM(weightInGms            IS NULL)                          AS missing_weight,
    SUM(outOfStock             IS NULL OR TRIM(outOfStock) = '') AS missing_out_of_stock,
    SUM(quantity               IS NULL)                          AS missing_quantity
FROM zepto_inventory_raw;
-- Supplied CSV result: no NULLs or blank values in these fields.

-- =====================================================================
-- C. BASIC STATISTICS (prices are still in source units / paise)
-- =====================================================================

-- C1. Min, max, average of numeric columns
SELECT
    MIN(mrp)                    AS min_mrp,
    MAX(mrp)                    AS max_mrp,
    ROUND(AVG(mrp), 2)          AS avg_mrp,
    MIN(discountedSellingPrice) AS min_price,
    MAX(discountedSellingPrice) AS max_price,
    MIN(discountPercent)        AS min_disc,
    MAX(discountPercent)        AS max_disc,
    ROUND(AVG(discountPercent), 2) AS avg_disc,
    MIN(availableQuantity)      AS min_avail_qty,
    MAX(availableQuantity)      AS max_avail_qty,
    MIN(weightInGms)            AS min_weight,
    MAX(weightInGms)            AS max_weight,
    MIN(quantity)               AS min_qty,
    MAX(quantity)               AS max_qty
FROM zepto_inventory_raw;
-- Observation: availableQuantity ranges from 0 to 6 in this dataset.
-- Treat it as the supplied stock-level field, not verified warehouse stock.

-- C2. Values in the outOfStock column
SELECT
       outOfStock,
       COUNT(*) AS rows_count,
       ROUND(
           COUNT(*) * 100.0 /
           (SELECT COUNT(*) FROM zepto_inventory_raw), 2
       ) AS pct_of_rows
FROM zepto_inventory_raw
GROUP BY outOfStock;

-- =====================================================================
-- D. INVALID VALUES
-- =====================================================================

-- D1. Count zero or impossible numeric values
SELECT
    SUM(mrp = 0)                         AS rows_mrp_zero,
    SUM(discountedSellingPrice = 0)      AS rows_price_zero,
    SUM(weightInGms = 0)                 AS rows_weight_zero,
    SUM(quantity = 0)                    AS rows_source_quantity_zero,
    SUM(discountedSellingPrice > mrp)    AS rows_price_above_mrp,
    SUM(discountPercent < 0 OR discountPercent > 100) AS rows_bad_discount
FROM zepto_inventory_raw;

-- D2. Show rows with zero values so treatment can be decided
SELECT
    row_id, Category, name, mrp, discountedSellingPrice,
    weightInGms, quantity, availableQuantity, outOfStock
FROM zepto_inventory_raw
WHERE mrp = 0
   OR discountedSellingPrice = 0
   OR weightInGms = 0
   OR quantity = 0
ORDER BY row_id;
-- Supplied CSV observations:
--   * 1 row has mrp = 0 and selling price = 0; excluded from clean data.
--   * 4 rows have weight = 0; treated as unknown (NULL) in this project.
--   * 6 rows have quantity = 0; retained as source_quantity = NULL.

-- =====================================================================
-- E. LOGIC CHECKS
-- =====================================================================

-- E1. Does discountPercent match the discount math?
-- Calculated discount % = (MRP - selling price) / MRP * 100.
-- A difference of up to 1 percentage point is allowed for rounding.
SELECT COUNT(*) AS rows_where_discount_is_wrong
FROM zepto_inventory_raw
WHERE mrp > 0
  AND ABS(
        ((mrp - discountedSellingPrice) * 100 / mrp)
        - discountPercent
      ) > 1;
-- Supplied CSV result: 0 rows exceed the 1-point tolerance.

-- E2. Is outOfStock consistent with availableQuantity?
-- Rule tested: outOfStock = TRUE <=> availableQuantity = 0.
SELECT
       UPPER(TRIM(outOfStock)) AS out_of_stock_flag,
       (availableQuantity = 0) AS qty_is_zero, -- 1 = yes; 0 = no
       COUNT(*) AS rows_count
FROM zepto_inventory_raw
GROUP BY
       UPPER(TRIM(outOfStock)),
       (availableQuantity = 0);
-- Supplied CSV result:
--   FALSE + qty_is_zero = 0 : 3,279 rows
--   TRUE  + qty_is_zero = 1 :   453 rows
-- The two fields are consistent in this supplied dataset.

-- =====================================================================
-- F. TEXT PROBLEMS
-- =====================================================================

-- F1. Count names with extra edge spaces, double quotes, double spaces,
--     or a hidden non-breaking space (NBSP).
-- NBSP is not the same character as a normal space.
SELECT
    SUM(CAST(name AS BINARY) <> CAST(TRIM(name) AS BINARY)) AS names_with_extra_spaces,
    SUM(INSTR(CAST(name AS BINARY), CAST('"' AS BINARY)) > 0) AS names_with_double_quotes,
    SUM(INSTR(CAST(name AS BINARY), CAST('  ' AS BINARY)) > 0) AS names_with_double_spaces,
    SUM(
        INSTR(
            CAST(name AS BINARY),
            CAST(CHAR(0xC2A0 USING utf8mb4) AS BINARY)
        ) > 0
    ) AS names_with_hidden_nbsp
FROM zepto_inventory_raw;

-- CHAR(0xC2A0 USING utf8mb4) creates the Unicode NBSP character.

-- F2. Examples (CONCAT with | makes edge spaces easier to spot)
SELECT
    row_id,
    CONCAT('|', name, '|') AS name_with_markers
FROM zepto_inventory_raw
WHERE CAST(name AS BINARY) <> CAST(TRIM(name) AS BINARY)
   OR name LIKE '%"%'
ORDER BY row_id
LIMIT 10;

-- F3. Replace NBSP with visible text so it can be identified
SELECT
    row_id,
    REPLACE(
        name,
        CHAR(0xC2A0 USING utf8mb4),
        '[NBSP]'
    ) AS name_with_nbsp_visible
FROM zepto_inventory_raw
WHERE INSTR(
    CAST(name AS BINARY),
    CAST(CHAR(0xC2A0 USING utf8mb4) AS BINARY)
) > 0
ORDER BY row_id
LIMIT 10;

-- =====================================================================
-- G. DUPLICATE ROWS
-- =====================================================================

-- G1. Rows repeated exactly within the same source category
SELECT
    MIN(Category) AS Category,
    MIN(name) AS name,
    mrp,
    discountPercent,
    availableQuantity,
    discountedSellingPrice,
    weightInGms,
    MIN(outOfStock) AS outOfStock,
    quantity,
    COUNT(*) AS times_repeated
FROM zepto_inventory_raw
GROUP BY
    CAST(Category AS BINARY),
    CAST(name AS BINARY),
    mrp,
    discountPercent,
    availableQuantity,
    discountedSellingPrice,
    weightInGms,
    CAST(outOfStock AS BINARY),
    quantity
HAVING COUNT(*) > 1;
-- Supplied CSV: the Listerine Cool Mint Mouthwash listing is repeated twice
-- within Personal Care and twice within Paan Corner (two duplicate groups).

-- =====================================================================
-- H. CATEGORY PROBLEM
-- =====================================================================
-- The source contains category labels whose product records appear to be
-- repeated under multiple labels. Matching summaries are a signal; the
-- exact-match query below demonstrates one of the repeated category pairs.

-- H1. Build a summary fingerprint for each category
SELECT
    Category,
    COUNT(*) AS row_count,
    SUM(mrp) AS sum_mrp,
    SUM(discountedSellingPrice) AS sum_selling_price,
    SUM(availableQuantity) AS sum_available_qty,
    SUM(UPPER(TRIM(outOfStock)) = 'TRUE') AS out_of_stock_rows
FROM zepto_inventory_raw
GROUP BY Category
ORDER BY row_count DESC, sum_mrp DESC;
-- Supplied CSV category groups with matching row counts and summaries:
--   * Cooking Essentials = Munchies (514 rows each)
--   * Packaged Food = Ice Cream & Desserts = Chocolates & Candies (388 each)
--   * Personal Care = Paan Corner (344 each)
--   * Dairy, Bread & Batter = Beverages (129 each)
-- Dataset-level validation confirms the records within each listed group
-- match across the other source fields. Category mapping remains a project
-- standardization decision, not an official Zepto category taxonomy.

-- H2. Exact row-level match count: Cooking Essentials vs Munchies
SELECT
    COUNT(*) AS cooking_rows,
    SUM(EXISTS (
        SELECT 1
        FROM zepto_inventory_raw AS m
        WHERE m.Category = 'Munchies'
          AND CAST(m.name AS BINARY) = CAST(c.name AS BINARY)
          AND m.mrp = c.mrp
          AND m.discountPercent = c.discountPercent
          AND m.availableQuantity = c.availableQuantity
          AND m.discountedSellingPrice = c.discountedSellingPrice
          AND m.weightInGms = c.weightInGms
          AND CAST(m.outOfStock AS BINARY) = CAST(c.outOfStock AS BINARY)
          AND m.quantity = c.quantity
    )) AS rows_with_exact_match_in_munchies
FROM zepto_inventory_raw AS c
WHERE c.Category = 'Cooking Essentials';
-- Supplied CSV result: 514 out of 514 rows have an exact match.

-- =====================================================================
-- I. UNIT PROBLEM: IS PRICE IN RUPEES OR PAISE?
-- =====================================================================

-- I1. Look at familiar products
SELECT DISTINCT name, mrp, discountedSellingPrice, weightInGms
FROM zepto_inventory_raw
WHERE TRIM(name) IN (
    'Onion',
    'Tomato Hybrid',
    'Tata Salt',
    'Mother Dairy Toned Milk Pouch'
)
ORDER BY name;
-- Example: Onion 1 kg has MRP 2,500 in the source data.
-- Interpreting the source price as paise gives Rs 25 (2,500 / 100).
-- The cleaning step converts both price columns to rupees.

-- =====================================================================
-- SUMMARY OF DATA-QUALITY FINDINGS / CLEANING TO-DO LIST
-- ---------------------------------------------------------------------
-- 1. Prices are interpreted as paise        -> divide by 100
-- 2. outOfStock is TRUE/FALSE text          -> convert to 1 / 0
-- 3. Product-name formatting issues         -> normalize text
-- 4. One row has non-positive prices        -> exclude from clean table
-- 5. Zero weight/source quantity             -> set to NULL (unknown)
-- 6. Exact repeated records                 -> deduplicate
-- 7. Repeated category groups                -> standardize category_group
-- 8. availableQuantity ranges from 0 to 6    -> retain as source stock level
-- 9. Name distinct counts depend on collation; use BINARY for exact names.
-- =====================================================================
