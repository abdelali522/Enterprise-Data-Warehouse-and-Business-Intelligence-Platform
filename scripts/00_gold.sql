DROP TABLE IF EXISTS gold.fact_sales, gold.dim_customers,
                     gold.dim_products, gold.dim_date;
GO

CREATE TABLE gold.dim_customers (
    customer_key INT NOT NULL PRIMARY KEY, customer_id INT,
    customer_number NVARCHAR(50), first_name NVARCHAR(50), last_name NVARCHAR(50),
    country NVARCHAR(50), marital_status NVARCHAR(50), gender NVARCHAR(50),
    birthdate DATE, create_date DATE
);
GO
INSERT INTO gold.dim_customers
SELECT ROW_NUMBER() OVER (ORDER BY c.cst_id),
       c.cst_id, c.cst_key, c.cst_firstname, c.cst_lastname,
       ISNULL(l.cntry, 'n/a'), c.cst_material_status,
       CASE WHEN c.cst_gndr <> 'n/a' THEN c.cst_gndr ELSE ISNULL(e.gen, 'n/a') END,
       e.bdate, c.cst_create_date
FROM silver.crm_cust_info c
LEFT JOIN silver.erp_cust_az12 e ON e.cid = c.cst_key
LEFT JOIN silver.erp_loc_a101  l ON l.cid = c.cst_key;

GO
CREATE TABLE gold.dim_products (
    product_key INT NOT NULL PRIMARY KEY, product_id INT,
    product_number NVARCHAR(50), product_name NVARCHAR(50), category_id NVARCHAR(50),
    category NVARCHAR(50), subcategory NVARCHAR(50), maintenance NVARCHAR(50),
    cost INT, product_line NVARCHAR(50), start_date DATE
);
GO
INSERT INTO gold.dim_products
SELECT ROW_NUMBER() OVER (ORDER BY p.prd_start_dt, p.prd_key),
       p.prd_id, p.prd_key, p.prd_nm, p.cat_id,
       c.cat, c.subcat, c.maintenance, p.prd_cost, p.prd_line, p.prd_start_dt
FROM silver.crm_prd_info p
LEFT JOIN silver.erp_px_cat_g1v2 c ON c.id = p.cat_id
WHERE p.prd_end_dt IS NULL;      -- current version only

GO
CREATE TABLE gold.dim_date (
    [date] DATE NOT NULL PRIMARY KEY, [year] INT, quarter_name CHAR(2),
    month_number INT, month_name NVARCHAR(20), year_month CHAR(7)
);
GO
DECLARE @from DATE, @to DATE;
SELECT @from = DATEFROMPARTS(YEAR(MIN(sls_order_dt)), 1, 1),
       @to   = DATEFROMPARTS(YEAR(MAX(sls_due_dt)), 12, 31)
FROM silver.crm_sales_details;

WITH d AS (
    SELECT @from AS dt
    UNION ALL
    SELECT DATEADD(DAY, 1, dt) FROM d WHERE dt < @to
)
INSERT INTO gold.dim_date
SELECT dt, YEAR(dt), CONCAT('Q', DATEPART(QUARTER, dt)), MONTH(dt),
       DATENAME(MONTH, dt), CONVERT(CHAR(7), dt, 126)
FROM d
OPTION (MAXRECURSION 0);

CREATE TABLE gold.fact_sales (
    order_number NVARCHAR(50) NOT NULL,
    product_key INT NOT NULL, customer_key INT NOT NULL,
    order_date DATE, shipping_date DATE, due_date DATE,
    sales_amount INT, quantity INT, price INT, unit_cost INT,
    FOREIGN KEY (product_key)  REFERENCES gold.dim_products (product_key),
    FOREIGN KEY (customer_key) REFERENCES gold.dim_customers (customer_key)
);
GO
INSERT INTO gold.fact_sales
SELECT s.sls_ord_num, p.product_key, c.customer_key,
       s.sls_order_dt, s.sls_ship_dt, s.sls_due_dt,
       s.sls_sales, s.sls_quantity, s.sls_price,
       COALESCE(   -- cost on the order date, otherwise the earliest cost
         (SELECT TOP (1) h.prd_cost FROM silver.crm_prd_info h
          WHERE h.prd_key = s.sls_prd_key AND h.prd_start_dt <= s.sls_order_dt
          ORDER BY h.prd_start_dt DESC),
         (SELECT TOP (1) h.prd_cost FROM silver.crm_prd_info h
          WHERE h.prd_key = s.sls_prd_key ORDER BY h.prd_start_dt))
FROM silver.crm_sales_details s
LEFT JOIN gold.dim_products  p ON p.product_number = s.sls_prd_key
LEFT JOIN gold.dim_customers c ON c.customer_id = s.sls_cust_id;
