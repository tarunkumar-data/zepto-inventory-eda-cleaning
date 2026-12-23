/* =====================================================================
   ZEPTO INVENTORY ANALYSIS | MySQL 8.0.46
   FILE  : 02_data_cleaning.sql
   STEP  : DATA CLEANING
   ---------------------------------------------------------------------
   PURPOSE
   Build a clean analytical table from zepto_inventory_raw while keeping
   the original raw table unchanged.

   IMPORTANT RUN NOTES
   1. This script DROPS and rebuilds zepto_inventory_clean and the
      project-generated vw_unique_listings view. It does not UPDATE or
      DELETE rows from zepto_inventory_raw.
   2. Re-running replaces the clean table and view. Manual changes made
      to those clean objects will be lost.
   3. Run after 00_setup_and_import.sql and 01_initial_eda.sql.
   4. The source column `quantity` has no confirmed business definition.
      It is retained as `source_quantity`; it is NOT called sales quantity
      or pack quantity.
   5. `availableQuantity` is retained as the source stock level (0-6 in
      this dataset), not described as exact warehouse inventory.
   6. Price bands, discount bands, and the Low Stock threshold are
      project-defined analytical labels, not official Zepto rules.

   CLEANING RULES
   1. Convert prices from paise to rupees (divide by 100).
   2. Convert outOfStock text TRUE/FALSE to numeric 1/0.
   3. Clean product names: NBSP, double quotes, curly apostrophe,
      repeated normal spaces, and leading/trailing normal spaces.
   4. Exclude rows where MRP or discounted selling price is <= 0.
   5. Set zero weight and zero source_quantity to NULL (unknown).
   6. Map EDA-verified identical source categories into category groups.
   7. Collapse repeated listing records within each category_group.
   8. Add derived analytical columns (discount amount, price/discount/
      weight bands, and stock status).
   9. Create a category-independent view of exact listing combinations.
   ===================================================================== */

USE zepto_project;

-- =====================================================================
-- STEP 0. REMOVE PREVIOUS PROJECT-GENERATED CLEANING OBJECTS
-- Drop the dependent view before dropping/rebuilding its base table.
-- The raw table is not touched.
-- =====================================================================

DROP VIEW IF EXISTS vw_unique_listings;
DROP TABLE IF EXISTS zepto_inventory_clean;

-- =====================================================================
-- STEP 1. CREATE THE CLEAN TABLE
-- source_category preserves the original label of the retained source row.
-- category_group is the standardized grouping used for category analysis.
-- source_quantity preserves the source `quantity` field without assuming
-- what that field means.
-- =====================================================================

CREATE TABLE zepto_inventory_clean (
    product_id          INT           NOT NULL AUTO_INCREMENT PRIMARY KEY,
    source_row_id       INT           NOT NULL,
    source_category     VARCHAR(100)  NOT NULL,
    category_group      VARCHAR(100)  NOT NULL,
    product_name        VARCHAR(255)  NOT NULL,
    mrp_rs              DECIMAL(10,2) NOT NULL,
    discount_pct        INT           NOT NULL,
    discounted_price_rs DECIMAL(10,2) NOT NULL,
    discount_amount_rs  DECIMAL(10,2) NOT NULL,
    available_qty       INT           NOT NULL,
    weight_gms          INT           NULL,
    source_quantity     INT           NULL,
    is_out_of_stock     TINYINT(1)    NOT NULL,
    stock_status        VARCHAR(20)   NOT NULL,
    price_band          VARCHAR(30)   NOT NULL,
    discount_band       VARCHAR(30)   NOT NULL,
    weight_band         VARCHAR(30)   NULL,

    INDEX idx_category_group (category_group),
    INDEX idx_product_name   (product_name),
    INDEX idx_stock_flag     (is_out_of_stock)
) ENGINE=InnoDB
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

-- =====================================================================
-- STEP 2. CLEAN, LABEL, RANK, AND INSERT
--
-- CTE 1: cleaned  - standardize source fields and apply basic corrections.
-- CTE 2: labelled - calculate useful analysis columns.
-- CTE 3: ranked   - number repeated listings; retain the lowest assigned
--                    source_row_id as a deterministic tie-breaker.
--
-- MySQL 8.0 supports a CTE before the SELECT part of INSERT ... SELECT.
-- =====================================================================

INSERT INTO zepto_inventory_clean
    (source_row_id, source_category, category_group, product_name,
     mrp_rs, discount_pct, discounted_price_rs, discount_amount_rs,
     available_qty, weight_gms, source_quantity, is_out_of_stock,
     stock_status, price_band, discount_band, weight_band)
WITH cleaned AS (
    SELECT
        row_id AS source_row_id,
        Category AS source_category,

        -- Rule 6: Map only category groups examined during Initial EDA.
        CASE
            WHEN Category IN ('Cooking Essentials', 'Munchies')
                THEN 'Cooking Essentials / Munchies'
            WHEN Category IN (
                'Packaged Food',
                'Ice Cream & Desserts',
                'Chocolates & Candies'
            ) THEN 'Packaged Food / Ice Cream / Chocolates'
            WHEN Category IN ('Personal Care', 'Paan Corner')
                THEN 'Personal Care / Paan Corner'
            WHEN Category IN ('Dairy, Bread & Batter', 'Beverages')
                THEN 'Dairy, Bread & Batter / Beverages'
            ELSE TRIM(Category)
        END AS category_group,

        -- Rule 3: NBSP -> normal space; remove double quotes; curly
        -- apostrophe -> straight apostrophe; collapse repeated spaces;
        -- then trim leading/trailing normal spaces.
        TRIM(
            REGEXP_REPLACE(
                REPLACE(
                    REPLACE(
                        REPLACE(
                            name,
                            CHAR(0xC2A0 USING utf8mb4),
                            ' '
                        ),
                        '"',
                        ''
                    ),
                    '’',
                    CHAR(39)
                ),
                ' {2,}',
                ' '
            )
        ) AS product_name,

        -- Rule 1: Source prices are interpreted as paise based on EDA.
        ROUND(mrp / 100, 2) AS mrp_rs,
        discountPercent AS discount_pct,
        ROUND(discountedSellingPrice / 100, 2) AS discounted_price_rs,

        availableQuantity AS available_qty,

        -- Rule 5: Zero means unknown for these two fields in this project.
        NULLIF(weightInGms, 0) AS weight_gms,
        NULLIF(quantity, 0) AS source_quantity,

        -- Rule 2: Convert only recognized TRUE/FALSE values.
        -- Unexpected text becomes NULL and fails the NOT NULL insert
        -- instead of being silently classified as FALSE.
        CASE
            WHEN UPPER(TRIM(outOfStock)) = 'TRUE'  THEN 1
            WHEN UPPER(TRIM(outOfStock)) = 'FALSE' THEN 0
            ELSE NULL
        END AS is_out_of_stock

    FROM zepto_inventory_raw

    -- Rule 4: Exclude rows with a non-positive MRP or selling price.
    WHERE mrp > 0
      AND discountedSellingPrice > 0
),

labelled AS (
    SELECT
        cleaned.*,

        -- Customer saving in rupees.
        ROUND(mrp_rs - discounted_price_rs, 2) AS discount_amount_rs,

        -- Project-defined stock classification. Low Stock threshold
        -- available_qty <= 2 is an analytical choice, not Zepto policy.
        CASE
            WHEN is_out_of_stock = 1 THEN 'Out of Stock'
            WHEN available_qty <= 2 THEN 'Low Stock'
            ELSE 'In Stock'
        END AS stock_status,

        -- Price bands use discounted selling price in rupees.
        CASE
            WHEN discounted_price_rs < 50  THEN '1. Under Rs 50'
            WHEN discounted_price_rs < 100 THEN '2. Rs 50 to <100'
            WHEN discounted_price_rs < 250 THEN '3. Rs 100 to <250'
            WHEN discounted_price_rs < 500 THEN '4. Rs 250 to <500'
            ELSE '5. Rs 500 and above'
        END AS price_band,

        -- Project-defined discount bands.
        CASE
            WHEN discount_pct = 0   THEN '1. No discount'
            WHEN discount_pct <= 10 THEN '2. 1-10%'
            WHEN discount_pct <= 20 THEN '3. 11-20%'
            WHEN discount_pct <= 30 THEN '4. 21-30%'
            ELSE '5. Above 30%'
        END AS discount_band,

        -- Weight bands; unknown weight remains NULL.
        CASE
            WHEN weight_gms IS NULL THEN NULL
            WHEN weight_gms < 100   THEN '1. Under 100 g'
            WHEN weight_gms < 250   THEN '2. 100-249 g'
            WHEN weight_gms < 500   THEN '3. 250-499 g'
            WHEN weight_gms < 1000  THEN '4. 500-999 g'
            ELSE                         '5. 1 kg and above'
        END AS weight_band

    FROM cleaned
),

ranked AS (
    SELECT
        labelled.*,
        ROW_NUMBER() OVER (
            PARTITION BY
                CAST(category_group AS BINARY),
                CAST(product_name AS BINARY),
                mrp_rs,
                discount_pct,
                discounted_price_rs,
                available_qty,
                weight_gms,
                source_quantity,
                is_out_of_stock
            ORDER BY source_row_id
        ) AS duplicate_rank
    FROM labelled
)

SELECT
    source_row_id,
    source_category,
    category_group,
    product_name,
    mrp_rs,
    discount_pct,
    discounted_price_rs,
    discount_amount_rs,
    available_qty,
    weight_gms,
    source_quantity,
    is_out_of_stock,
    stock_status,
    price_band,
    discount_band,
    weight_band
FROM ranked
WHERE duplicate_rank = 1
ORDER BY source_row_id;

-- =====================================================================
-- STEP 3. CREATE CATEGORY-INDEPENDENT UNIQUE LISTINGS VIEW
--
-- This view removes exact repeated listing combinations across category
-- groups. It does NOT identify a product by name alone: different prices,
-- weights, stock values, or other listing attributes remain separate.
-- Use this view for overall listing-level metrics where category membership
-- is not needed. Use zepto_inventory_clean for category-level analysis.
-- =====================================================================

CREATE VIEW vw_unique_listings AS
SELECT
    product_id,
    product_name,
    mrp_rs,
    discount_pct,
    discounted_price_rs,
    discount_amount_rs,
    available_qty,
    weight_gms,
    source_quantity,
    is_out_of_stock,
    stock_status,
    price_band,
    discount_band,
    weight_band
FROM (
    SELECT
        c.*,
        ROW_NUMBER() OVER (
            PARTITION BY
                CAST(product_name AS BINARY),
                mrp_rs,
                discount_pct,
                discounted_price_rs,
                available_qty,
                weight_gms,
                source_quantity,
                is_out_of_stock
            ORDER BY product_id
        ) AS listing_rank
    FROM zepto_inventory_clean AS c
) AS ranked_listings
WHERE listing_rank = 1;

-- =====================================================================
-- STEP 4. CLEANING REPORT
-- The 1,764 reduction includes category mapping and repeated-listing
-- deduplication; it is not only the original exact-duplicate row count.
-- =====================================================================

SELECT
    '1. Raw rows loaded' AS step,
    COUNT(*) AS row_count
FROM zepto_inventory_raw

UNION ALL

SELECT
    '2. Excluded: non-positive MRP or selling price',
    COUNT(*)
FROM zepto_inventory_raw
WHERE mrp <= 0 OR discountedSellingPrice <= 0

UNION ALL

SELECT
    '3. Repeated listings collapsed after category mapping and deduplication',
    (SELECT COUNT(*)
     FROM zepto_inventory_raw
     WHERE mrp > 0 AND discountedSellingPrice > 0)
    - (SELECT COUNT(*) FROM zepto_inventory_clean)

UNION ALL

SELECT
    '4. Final rows in zepto_inventory_clean',
    COUNT(*)
FROM zepto_inventory_clean

UNION ALL

SELECT
    '5. Category-independent unique listing combinations',
    COUNT(*)
FROM vw_unique_listings;

-- Expected row-count story for the supplied CSV:
-- Raw 3,732 - excluded row 1 - repeated listings collapsed 1,764
-- = clean category-level listings 1,967.
-- Category-independent unique listing combinations = 1,800.

-- =====================================================================
-- STEP 4.2. COUNT VALUES MARKED AS UNKNOWN
-- =====================================================================

SELECT
    SUM(weight_gms IS NULL) AS unknown_weight_rows,
    SUM(source_quantity IS NULL) AS unknown_source_quantity_rows
FROM zepto_inventory_clean;

-- Expected for the supplied CSV after deduplication:
-- unknown_weight_rows = 2; unknown_source_quantity_rows = 3.

-- =====================================================================
-- STEP 5. VALIDATE THE CLEAN TABLE
-- The following quality-check counts are expected to return 0.
-- =====================================================================

SELECT
    SUM(
        CAST(product_name AS BINARY)
        <> CAST(TRIM(product_name) AS BINARY)
    ) AS names_with_extra_spaces,

    SUM(
        INSTR(CAST(product_name AS BINARY), CAST('"' AS BINARY)) > 0
    ) AS names_with_quotes,

    SUM(
        INSTR(CAST(product_name AS BINARY), CAST('  ' AS BINARY)) > 0
    ) AS names_with_double_spaces,

    SUM(
        INSTR(
            CAST(product_name AS BINARY),
            CAST(CHAR(0xC2A0 USING utf8mb4) AS BINARY)
        ) > 0
    ) AS names_with_hidden_nbsp,

    SUM(mrp_rs <= 0 OR discounted_price_rs <= 0) AS invalid_prices,
    SUM(discounted_price_rs > mrp_rs) AS price_above_mrp,

    SUM(
        ABS(
            ((mrp_rs - discounted_price_rs) * 100 / mrp_rs)
            - discount_pct
        ) > 1
    ) AS wrong_discount_pct,

    SUM((is_out_of_stock = 1) <> (available_qty = 0))
        AS stock_flag_mismatch,

    SUM(weight_gms = 0 OR source_quantity = 0)
        AS zero_values_left

FROM zepto_inventory_clean;

-- =====================================================================
-- STEP 5.2. CHECK FOR REPEATED LISTINGS INSIDE EACH CATEGORY GROUP
-- Expected result: zero rows.
-- =====================================================================

SELECT
    category_group,
    product_name,
    mrp_rs,
    discount_pct,
    discounted_price_rs,
    available_qty,
    weight_gms,
    source_quantity,
    is_out_of_stock,
    COUNT(*) AS times_repeated
FROM zepto_inventory_clean
GROUP BY
    CAST(category_group AS BINARY),
    CAST(product_name AS BINARY),
    mrp_rs,
    discount_pct,
    discounted_price_rs,
    available_qty,
    weight_gms,
    source_quantity,
    is_out_of_stock
HAVING COUNT(*) > 1;

-- =====================================================================
-- STEP 5.3. QUICK LOOK AT THE FINAL CLEAN DATA
-- =====================================================================

SELECT *
FROM zepto_inventory_clean
ORDER BY product_id
LIMIT 10;

-- End of 02_data_cleaning.sql
