/* =====================================================================
   ZEPTO INVENTORY ANALYSIS | MySQL 8.0
   FILE  : 00_setup_and_import.sql
   STEP  : Project setup + loading the raw data
   ---------------------------------------------------------------------
   WHAT THIS FILE DOES
   1. Creates the database and RAW table using the CSV's 9 columns.
   2. Optionally loads data/zepto_v3.csv into the raw table.
   3. Adds a generated row_id to identify rows in this database table.
   4. Checks the imported row count (expected: 3,732).

   RUN ORDER (FILES CURRENTLY IN THIS REPOSITORY)
   00_setup_and_import.sql -> 01_initial_eda.sql -> 02_data_cleaning.sql

   IMPORTANT
   - Run the row_id ALTER TABLE step only once.
   - Only uncomment LOAD DATA when zepto_inventory_raw is empty.
   - If the data is already imported, keep LOAD DATA commented.
   - Update the CSV path before uncommenting LOAD DATA.
   ===================================================================== */

-- ---------------------------------------------------------------------
-- 1. CREATE DATABASE
-- ---------------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS zepto_project;
USE zepto_project;

-- ---------------------------------------------------------------------
-- 2. CREATE THE RAW TABLE
-- Keep the original raw data unchanged after loading.
-- utf8mb4_0900_ai_ci makes the case-/accent-insensitive DISTINCT examples
-- in 01_initial_eda.sql reproducible on MySQL 8.0.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS zepto_inventory_raw (
    Category               VARCHAR(100),
    name                   VARCHAR(255),
    mrp                    DECIMAL(10,2),
    discountPercent        INT,
    availableQuantity      INT,
    discountedSellingPrice DECIMAL(10,2),
    weightInGms            INT,
    outOfStock             VARCHAR(10),
    quantity               INT
) ENGINE=InnoDB
  DEFAULT CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

-- ---------------------------------------------------------------------
-- 3. LOAD THE CSV (OPTIONAL)
-- Run this only when zepto_inventory_raw is EMPTY.
-- The supplied CSV uses CRLF line endings and has a header row.
-- Before running, replace the example path with your own full file path.
-- For the MySQL command-line client, LOCAL INFILE must be enabled, e.g.:
--   mysql --local-infile=1 -u root -p
-- MySQL Workbench may require LOCAL INFILE to be enabled in its settings.
-- ---------------------------------------------------------------------
/*
LOAD DATA LOCAL INFILE 'C:/path/to/zepto_v3.csv'
INTO TABLE zepto_inventory_raw
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
       OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 LINES;
*/

-- ---------------------------------------------------------------------
-- 4. ADD row_id (RUN THIS STEP ONLY ONCE)
-- The CSV has no source ID column. This ALTER TABLE assigns generated IDs
-- to the rows currently in the table. Treat row_id as a database-generated
-- identifier, NOT as a source-provided product ID or proof of CSV row order.
-- It provides a stable tie-breaker after assignment when repeated records
-- are collapsed. If row_id already exists, do not run this ALTER again.
-- ---------------------------------------------------------------------
ALTER TABLE zepto_inventory_raw
ADD COLUMN row_id INT NOT NULL AUTO_INCREMENT PRIMARY KEY FIRST;

-- ---------------------------------------------------------------------
-- 5. LOAD CHECK (expected: 3,732 rows for the supplied CSV)
-- ---------------------------------------------------------------------
SELECT COUNT(*)    AS total_rows_loaded,
       MIN(row_id) AS first_row_id,
       MAX(row_id) AS last_row_id
FROM zepto_inventory_raw;
