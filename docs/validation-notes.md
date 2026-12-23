# Validation Notes — Zepto Inventory EDA & Data Cleaning

This document records the data checks and independent transformation checks performed on the CSV included in this repository at `data/zepto_v3.csv`.

## Dataset provenance and repository copy

- **Dataset:** Zepto Inventory Dataset
- **Kaggle publisher/uploader:** Palvinder (`palvinder2006`)
- **Source:** [Kaggle dataset page](https://www.kaggle.com/datasets/palvinder2006/zepto-inventory-dataset)
- **Licence:** MIT License, as checked by the repository owner on the Kaggle listing
- **Repository path:** `data/zepto_v3.csv`
- **File size:** 300,234 bytes
- **SHA-256:** `05f33e67581ebc768f380b82acbef664487341249a26bd149f2293528e35fc0f`

The CSV is included in the public repository. It is third-party material attributed to its Kaggle publisher, not a dataset created by the project author. The dataset licence does not automatically apply to the repository's SQL scripts or documentation. Retain any original copyright and permission notice supplied with the dataset when redistributing it. No separate licence is declared here for the project SQL or documentation.

## Dataset-level checks

The included CSV was read and checked programmatically. It contains **3,732 data rows and 9 columns**, excluding the header.

| Validation | Result from included CSV |
|---|---:|
| Data rows | 3,732 |
| Source columns | 9 |
| NULL values across source columns | 0 |
| Blank `Category` values | 0 |
| Blank `name` values | 0 |
| Blank `outOfStock` values | 0 |
| `outOfStock = FALSE` | 3,279 |
| `outOfStock = TRUE` | 453 |
| `availableQuantity` minimum / maximum | 0 / 6 |
| Zero MRP rows | 1 |
| Zero discounted selling-price rows | 1 |
| Zero weight rows | 4 |
| Zero source `quantity` rows | 6 |
| Selling price above MRP rows | 0 |
| Discount outside 0–100 rows | 0 |
| Discount arithmetic mismatches beyond 1 percentage point | 0 |
| Stock-flag / zero-availability mismatches | 0 |
| Exact unique product names (case-sensitive) | 1,681 |

## Category-group cross-check

The source records were compared across all non-category fields for the category groups used by the cleaning script. The included CSV contains matching row sets for these groups:

- Cooking Essentials / Munchies — 514 rows in each source category
- Packaged Food / Ice Cream & Desserts / Chocolates & Candies — 388 rows in each source category
- Personal Care / Paan Corner — 344 rows in each source category
- Dairy, Bread & Batter / Beverages — 129 rows in each source category

These category-group labels are project-defined standardizations based on matching records in this dataset. They are not official Zepto business taxonomy.

## Independent transformation cross-check

The documented transformations in `sql/02_data_cleaning.sql` were independently applied to the included CSV to check expected row counts:

| Check | Cross-checked result |
|---|---:|
| Source rows with positive MRP and discounted selling price | 3,731 |
| Rows in cleaned category-level table after category-group deduplication | 1,967 |
| Repeated rows collapsed after category grouping and deduplication | 1,764 |
| Category-independent unique listing combinations | 1,800 |
| Unknown weight values after deduplication | 2 |
| Unknown source `quantity` values after deduplication | 3 |

The 1,764 reduction is not only the count of the exact duplicate rows detected in the raw EDA step. It is the total number of valid-price rows collapsed after the cleaning script's category mapping and listing-level deduplication rules.

## SQL review and execution limitation

The CSV contents and the documented transformation counts were checked programmatically outside MySQL. The SQL scripts received a static logic review, but they were **not executed against a live MySQL server as part of this validation**.

Before describing the SQL scripts as fully tested, run them in MySQL 8.0 and compare the actual result sets with the expected values above. Also confirm collation-dependent distinct-name counts (including the A4/A5 checks in `sql/01_initial_eda.sql`) in the target MySQL instance.

The `row_id` added by `sql/00_setup_and_import.sql` is a generated database identifier. It is not a source-provided identifier and does not, by itself, prove the original CSV row order.

## Scope and assumptions

- The source field `quantity` has no confirmed business definition and is retained as `source_quantity`.
- `availableQuantity` is treated as a source stock-level field; its 0–6 range does not prove it is an exact warehouse unit count.
- The `Low Stock` threshold, price bands, and discount bands are project-defined analytical choices, not official Zepto rules.
- The price conversion from paise to rupees is based on the familiar-product checks documented in the EDA script.
- The project is an independent educational analysis and is not affiliated with or endorsed by Zepto.

## Repository dataset status

The dataset file is included in this repository at `data/zepto_v3.csv`. The validation notes refer to this repository copy; readers do not need to obtain a separate local copy before following the project instructions.
