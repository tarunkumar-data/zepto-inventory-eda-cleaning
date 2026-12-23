# Zepto Inventory EDA & Data Cleaning | MySQL 8.0

**Project status:** In progress  
**Database:** MySQL 8.0 (scripts prepared for MySQL 8.0.46)  
**Tools:** MySQL, SQL, MySQL Workbench  
**Dataset file:** `data/zepto_v3.csv`

## Project overview

This portfolio project explores the Zepto inventory dataset using MySQL. The work currently covers initial exploratory data analysis (EDA) and a SQL data-cleaning workflow. The purpose is to inspect the source data, identify data-quality issues, and prepare a separate analytical table for further analysis.

The raw table, `zepto_inventory_raw`, is retained as the source table. The cleaning script creates `zepto_inventory_clean` rather than updating or deleting records in the raw table.

This is an independent educational project. It is not an official Zepto report and is not affiliated with or endorsed by Zepto.

## Repository structure

```text
zepto-inventory-eda-cleaning/
├── README.md
├── data/
│   ├── README.md
│   └── zepto_v3.csv
├── docs/
│   └── validation-notes.md
└── sql/
    ├── 00_setup_and_import.sql
    ├── 01_initial_eda.sql
    └── 02_data_cleaning.sql
```

The CSV is included in this repository at `data/zepto_v3.csv`.

## Dataset source, attribution, and licence

The project uses the **Zepto Inventory Dataset** published on Kaggle by **Palvinder** (`palvinder2006`).

- **Dataset page:** [Zepto Inventory Dataset on Kaggle](https://www.kaggle.com/datasets/palvinder2006/zepto-inventory-dataset)
- **Kaggle publisher/uploader:** Palvinder (`palvinder2006`)
- **Licence shown on the Kaggle listing:** MIT License (as checked by the repository owner)
- **Repository copy:** `data/zepto_v3.csv`

The dataset is third-party material. The original dataset is attributed to its Kaggle publisher; it was not created by the author of this analysis project. The dataset is included here with attribution and according to the MIT licence identified on its Kaggle listing. Any copyright and permission notice supplied with the original dataset should be retained when redistributing it.

The dataset's licence applies to the dataset as identified by its publisher. It does not automatically place the SQL scripts or project documentation under the same licence. No separate licence is declared here for the SQL scripts or documentation.

## Dataset overview

The included CSV contains **3,732 data rows and 9 source columns** (excluding the header row).

| Source column | Description used in this project |
|---|---|
| `Category` | Source product-category label |
| `name` | Product/listing name |
| `mrp` | Source MRP value; EDA indicates the values are in paise |
| `discountPercent` | Source discount percentage |
| `availableQuantity` | Source availability/stock-level value |
| `discountedSellingPrice` | Source discounted selling-price value; EDA indicates the values are in paise |
| `weightInGms` | Product weight in grams |
| `outOfStock` | Source TRUE/FALSE stock flag |
| `quantity` | Source quantity field; its business meaning is not confirmed |

The CSV does not contain a source-provided ID column. The setup script adds a generated `row_id` in MySQL after import. This is a database-generated identifier, not a product ID and not proof of the original CSV row order.

## SQL execution order

Run the scripts in this order:

1. `sql/00_setup_and_import.sql` — creates the database and raw table, optionally imports the CSV, adds a generated `row_id`, and checks the imported row count.
2. `sql/01_initial_eda.sql` — examines the raw data using `SELECT` statements; it does not change the raw table.
3. `sql/02_data_cleaning.sql` — creates a separate cleaned table, creates `vw_unique_listings`, and runs validation checks.

Post-cleaning EDA and business analysis are future stages and are not included in the current repository.

### Importing the included CSV

The dataset file is already included at `data/zepto_v3.csv`. The `LOAD DATA LOCAL INFILE` block in `00_setup_and_import.sql` is commented out by default.

To use that import method:

1. Open `sql/00_setup_and_import.sql`.
2. Replace the example path `C:/path/to/zepto_v3.csv` with the full local path to this repository's `data/zepto_v3.csv` file. For example, on Windows it may look like `C:/Users/YourName/Downloads/zepto-inventory-eda-cleaning/data/zepto_v3.csv`.
3. Uncomment the `LOAD DATA LOCAL INFILE` statement.
4. Ensure `LOCAL INFILE` is enabled for your MySQL client/connection. For the MySQL command-line client, one example is `mysql --local-infile=1 -u root -p`.
5. Run the import only when `zepto_inventory_raw` is empty.

The supplied CSV has a header row and CRLF line endings. The import statement skips the header and uses CRLF as its line terminator. If the file is edited or replaced, check its format before reusing these settings.

**Alternative — MySQL Workbench Table Data Import Wizard:**

1. Run only the database and raw-table creation sections (steps 1 and 2) of `00_setup_and_import.sql`.
2. Use the import wizard to load the nine CSV columns from `data/zepto_v3.csv` into `zepto_inventory_raw`.
3. Run the `ALTER TABLE ... ADD COLUMN row_id` statement (step 4) and the row-count check (step 5).

Do not use both import methods for the same data. Do not import into a raw table that already contains the CSV rows, because that will duplicate the records. Run the `row_id` ALTER statement only once.

### Re-running the cleaning script

`02_data_cleaning.sql` drops and rebuilds only these project-generated clean objects:

- `vw_unique_listings`
- `zepto_inventory_clean`

It does not update or delete rows in `zepto_inventory_raw`. Any manual changes made to the clean table or view will be lost when the script is run again.

## Initial EDA: checks performed

The initial EDA script checks:

- Dataset shape and column data types
- NULL and blank values
- Numeric summaries and stock-flag distribution
- Zero/invalid values and discount arithmetic
- Consistency between `outOfStock` and `availableQuantity`
- Product-name formatting, including whitespace, quotes, and non-breaking spaces
- Exact repeated rows
- Repeated product records appearing under multiple category labels
- Whether source prices are represented in paise rather than rupees

### Key observations from the included CSV

- 3,732 data rows and 9 source columns.
- No NULL or blank values were found in the nine source fields.
- `availableQuantity` ranges from 0 to 6 in this dataset.
- 3,279 rows have `outOfStock = FALSE`; 453 have `outOfStock = TRUE`.
- One row has zero MRP and zero discounted selling price.
- Four rows have zero weight; six rows have zero in the source `quantity` field.
- No selling-price-above-MRP rows were found.
- No discount arithmetic mismatches were found beyond the EDA script's 1-percentage-point tolerance.
- The source stock flag agrees with whether `availableQuantity` is zero in the included CSV.
- Source prices are interpreted as paise based on familiar-product checks; the cleaning script divides them by 100 to express them in rupees.

These are observations about this dataset, not official statements about Zepto's inventory or stock-management rules.

## Data-cleaning approach

The cleaning script:

1. Preserves the raw table and creates `zepto_inventory_clean` separately.
2. Converts MRP and discounted selling price from the source paise values into rupees.
3. Converts the source TRUE/FALSE stock flag into numeric 1/0.
4. Normalizes product-name text (NBSP, double quotes, curly apostrophe, repeated spaces, and edge spaces).
5. Excludes rows where MRP or discounted selling price is non-positive.
6. Changes zero weight and zero source `quantity` values to `NULL` to represent unknown values.
7. Applies project-defined category groups to source labels whose records match in the included data.
8. Deduplicates repeated listing combinations within each category group.
9. Adds derived fields: discount amount, stock status, price band, discount band, and weight band.
10. Creates `vw_unique_listings` for category-independent listing-level analysis.

### Important assumptions

- The source field `quantity` has no confirmed business definition. It is retained as `source_quantity`; it is not assumed to mean sales quantity or pack quantity.
- `availableQuantity` is treated as the source stock-level field. Its 0–6 range does not establish that it is the exact number of units in a warehouse.
- The `Low Stock` threshold (`available_qty <= 2`), price bands, and discount bands are project-defined analytical labels, not official Zepto rules.
- Category groups are a standardization choice based on repeated records in the included dataset. They should not be represented as official Zepto category definitions.
- `vw_unique_listings` removes matching listing combinations across categories. Use `zepto_inventory_clean` when category-group analysis is required.

## Expected cleaning counts

For the included CSV, independently applying the transformations documented in the cleaning script gives these expected counts:

| Check | Expected result |
|---|---:|
| Raw rows | 3,732 |
| Rows excluded for non-positive MRP or selling price | 1 |
| Rows in `zepto_inventory_clean` | 1,967 |
| Rows collapsed after category grouping and deduplication | 1,764 |
| Rows in `vw_unique_listings` | 1,800 |
| Unknown weight values after deduplication | 2 |
| Unknown `source_quantity` values after deduplication | 3 |

These values were cross-checked against the included CSV by independently applying the documented transformations. They are expected outputs, not a claim that the SQL scripts have been executed in a live MySQL server. Run the scripts in MySQL 8.0 and compare the actual result sets with the expected values above. Collation-sensitive distinct-name counts in the EDA script should also be confirmed in the target MySQL instance.

## Current project progress

- **Initial EDA:** The EDA script and documented observations are prepared.
- **Data cleaning:** The cleaning workflow is implemented in SQL and its expected row counts were independently cross-checked against the CSV. Live MySQL execution and review of the SQL result sets should be completed before describing the script execution as fully verified.
- **Post-cleaning EDA:** Planned; not included yet.
- **Business analysis:** Planned; not included yet.

The repository describes the work completed so far and labels future or not-yet-live-verified stages accordingly.

For detailed checks, expected counts, and limitations, see [`docs/validation-notes.md`](docs/validation-notes.md).

---

*Educational portfolio project. Dataset attribution is provided above. This project is independent and is not an official Zepto report or endorsement.*
