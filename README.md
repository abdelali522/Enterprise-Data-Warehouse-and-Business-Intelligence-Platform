# Sales Data Warehouse and BI Report

A data warehouse on SQL Server that combines CRM and ERP sales data into a star schema, with a Power BI report on top.

## Architecture

    CSV files  ->  bronze (raw)  ->  silver (cleaned)  ->  gold (star schema)  ->  Power BI

| Layer | Purpose |
|---|---|
| bronze | Exact copy of the source files |
| silver | Cleaned and standardised, still one table per source |
| gold | Dimensions, fact table and report views |

## Source data

| File | Rows | Content |
|---|---|---|
| bronze.crm_cust_info.csv | 18,493 | Customers |
| bronze.crm_prd_info.csv | 397 | Products and their cost history |
| bronze.crm_sales_details.csv | 60,398 | Sales lines |
| bronze.erp_cust_az12.csv | 18,483 | Birthdate and gender |
| bronze.erp_loc_a101.csv | 18,484 | Customer country |
| bronze.erp_px_cat_g1v2.csv | 37 | Product categories |

## Star schema

                      dim_date
                         |
    dim_customers --- fact_sales --- dim_products

| Table | Rows | Description |
|---|---|---|
| gold.fact_sales | 60,398 | One row per order per product |
| gold.dim_customers | 18,484 | One row per customer |
| gold.dim_products | 295 | Current products |
| gold.dim_date | calendar | One row per day |
| gold.report_customers (view) | 18,482 | Segment, age group, spending |
| gold.report_products (view) | 130 | Performance, cost, profit |

## Requirements

- SQL Server 2017 or later on Windows, and SSMS
- Power BI Desktop
- A database named DataWarehouse

## Setup

1. Put the six bronze CSV files in one folder.
2. In 01_bronze.sql, set the folder path in @dir. The SQL Server service account needs read access to it.
3. Run in SSMS, in this order:

| Script | Does |
|---|---|
| 01_bronze.sql | Creates schemas and bronze tables, loads the CSVs |
| 02_silver.sql | Cleans the data |
| 03_gold_star.sql | Builds the star schema |
| 04_report_views.sql | Creates the report views |

Warning: scripts 01 to 03 drop and recreate their tables.

To reload after new files arrive:

    EXEC bronze.load_bronze;
    EXEC silver.load_silver;
    EXEC gold.load_gold;

## Cleaning rules

- Duplicate customers: the newest record is kept. Rows without an ID are dropped.
- Codes become readable values (gender, marital status, country, product line).
- Invalid order dates become empty.
- Wrong or missing sales amounts and prices are recalculated.
- Customer IDs are reformatted so CRM and ERP match.
- Gender comes from CRM first, then ERP.
- Product end dates are rebuilt from the next version's start date.
- The pedal category code CO_PE is mapped to CO_PD.

## Check values

| Measure | Value |
|---|---|
| Sales lines | 60,398 |
| Orders | 27,659 |
| Total sales | 29,356,250 |
| Estimated gross profit | 12,390,128 |
| Estimated margin | 42% |

## Power BI report

Connect with Get data > SQL Server, database DataWarehouse, Import mode. Load the four gold tables and two report views, and remove the "gold " prefix from their names.

### Relationships

| From | To | Type |
|---|---|---|
| dim_customers[customer_key] | fact_sales[customer_key] | One to many, single direction |
| dim_products[product_key] | fact_sales[product_key] | One to many, single direction |
| dim_date[date] | fact_sales[order_date] | One to many, single direction |
| dim_customers[customer_key] | report_customers[customer_key] | One to one, both directions |
| dim_products[product_key] | report_products[product_key] | One to one, both directions |

Mark dim_date as the date table and sort month_name by month_number.

### Measures

    Total Sales = SUM(fact_sales[sales_amount])
    Total Orders = DISTINCTCOUNT(fact_sales[order_number])
    Total Customers = DISTINCTCOUNT(fact_sales[customer_key])
    Gross Profit = [Total Sales] - SUMX(fact_sales, fact_sales[quantity] * fact_sales[unit_cost])
    Margin % = DIVIDE([Gross Profit], [Total Sales])

### Pages

| Page | Content |
|---|---|
| Overview | Key figure cards, monthly sales, sales by category and country, year slicer |
| Customers | Segments, age groups, gender, top 10 customers |
| Products | Category matrix, product segments, top and bottom 10 products |

## Known limitations

- The data covers 2010-12-29 to 2014-01-28, so 2010 and 2014 are partial years.
- 19 sales lines (4,992 in sales) have no valid order date. They appear in overall totals only.
- Profit is an estimate: orders older than a product's first cost record use that first cost.
- Segments are calculated over all history, so the year slicer does not change how they are assigned.
- Age is calculated from today's date. Recency is measured from the latest order in the data.
- Some customer names have garbled accents in the source file.
- Customer create dates are later than the sales, so they are not signup dates.
