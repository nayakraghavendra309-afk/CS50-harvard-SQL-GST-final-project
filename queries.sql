-----------------------------------------------------------------------
-- 1. SEED DATA: ACCOUNTS, CATEGORIES, SUPPLIERS, CUSTOMERS & PRODUCTS
-----------------------------------------------------------------------

-- Add business and personal accounts
INSERT INTO accounts (name, account_type, balance) VALUES
('HDFC Business Current', 'Business Bank', 50000.00),
('SBI Personal Savings', 'Personal Bank', 12000.00),
('Petty Cash', 'Cash', 2500.00);

-- Add personal finance categories
INSERT INTO categories (name, flow_type) VALUES
('Owner Draw', 'Income'),
('Groceries & Diet', 'Expense'),
('Gym & Supplements', 'Expense'),
('Utilities & Internet', 'Expense');

-- Add raw material suppliers (State code 27 = Maharashtra, 24 = Gujarat)
INSERT INTO suppliers (name, gstin, state_code, phone) VALUES
('Nashik ChemSupply Co.', '27AABCN1234F1Z5', '27', '9822011223'),
('Vapi Packaging Solutions', '24AAACV5678G1Z9', '24', '9879044556');

-- Add raw materials with initial opening stock
INSERT INTO raw_materials (supplier_id, name, unit, unit_cost, current_stock) VALUES
(1, 'Pine Oil Concentrate', 'liters', 180.00, 50.0),
(1, 'SLS Surfactant', 'liters', 95.00, 100.0),
(2, '1L HDPE Bottle with Cap', 'units', 14.50, 500.0),
(2, '500ml Pump Dispenser Bottle', 'units', 22.00, 300.0);

-- Add finished products (HSN 3402 = Cleaning preparations, 18% GST)
INSERT INTO products (sku, name, hsn_code, gst_rate, selling_price, stock_quantity) VALUES
('NET-FLR-1L', 'Netto Pine Floor Cleaner 1L', '3402', 18.0, 120.00, 0),
('NET-HND-500', 'Netto Antibacterial Hand Wash 500ml', '3402', 18.0, 95.00, 0);

-- Add B2B and B2C customers (27 = Maharashtra Intra-State, 29 = Karnataka Inter-State)
INSERT INTO customers (name, gstin, state_code, email) VALUES
('Panchavati Supermart', '27AADCP9988K1Z2', '27', 'orders@panchavatimart.in'),
('Indiranagar Retail Hub', '29AABCI7766M1Z8', '29', 'procurement@indiranagarhub.com'),
('Walk-in Retail Customer', NULL, '27', NULL);

-----------------------------------------------------------------------
-- 2. MANUFACTURING RUNS (TESTS INVENTORY TRIGGERS & COGS VIEW)
-----------------------------------------------------------------------

-- Log Batch 1: 100 units of Netto Pine Floor Cleaner 1L
INSERT INTO batches (product_id, batch_code, units_produced, production_date)
VALUES (1, 'BATCH-2026-001', 100, '2026-11-01');

-- Assign raw materials consumed in Batch 1 (Trigger deducts from raw_materials)
INSERT INTO batch_materials (batch_id, material_id, quantity_used) VALUES
(1, 1, 10.0),  -- 10 liters Pine Oil Concentrate
(1, 2, 5.0),   -- 5 liters SLS Surfactant
(1, 3, 100.0); -- 100 1L HDPE Bottles

-- Log Batch 2: 80 units of Netto Hand Wash 500ml
INSERT INTO batches (product_id, batch_code, units_produced, production_date)
VALUES (2, 'BATCH-2026-002', 80, '2026-11-05');

INSERT INTO batch_materials (batch_id, material_id, quantity_used) VALUES
(2, 2, 8.0),   -- 8 liters SLS Surfactant
(2, 4, 80.0);  -- 80 500ml Pump Bottles

-----------------------------------------------------------------------
-- 3. SALES & GST INVOICING (TESTS STOCK DEDUCTION & CGST/SGST VS IGST)
-----------------------------------------------------------------------

-- Invoice 1: Intra-State B2B sale in Maharashtra (State 27 -> CGST 9% + SGST 9%)
INSERT INTO invoices (invoice_number, customer_id, account_id, invoice_date, status)
VALUES ('INV-2026-101', 1, 1, '2026-11-10', 'Paid');

INSERT INTO invoice_items (invoice_id, product_id, quantity, unit_price, gst_rate) VALUES
(1, 1, 40, 120.00, 18.0),
(1, 2, 30, 95.00, 18.0);

-- Invoice 2: Inter-State B2B sale to Karnataka (State 29 -> IGST 18%)
INSERT INTO invoices (invoice_number, customer_id, account_id, invoice_date, status)
VALUES ('INV-2026-102', 2, 1, '2026-11-15', 'Unpaid');

INSERT INTO invoice_items (invoice_id, product_id, quantity, unit_price, gst_rate) VALUES
(2, 1, 50, 115.00, 18.0); -- Bulk discounted unit price

-- Invoice 3: Intra-State B2C walk-in sale (No GSTIN, State 27 -> CGST + SGST)
INSERT INTO invoices (invoice_number, customer_id, account_id, invoice_date, status)
VALUES ('INV-2026-103', 3, 3, '2026-11-20', 'Paid');

INSERT INTO invoice_items (invoice_id, product_id, quantity, unit_price, gst_rate) VALUES
(3, 2, 10, 95.00, 18.0);

-----------------------------------------------------------------------
-- 4. PERSONAL FINANCE TRANSACTIONS (TESTS BALANCE UPDATE TRIGGER)
-----------------------------------------------------------------------

-- Record an owner draw into Personal Savings and log personal expenses
INSERT INTO personal_transactions (account_id, category_id, amount, transaction_date, notes) VALUES
(2, 1, 15000.00, '2026-11-12', 'Monthly owner draw from business profits'),
(2, 2, 3200.00, '2026-11-14', 'Weekly groceries, eggs, and chicken breast'),
(2, 3, 1800.00, '2026-11-16', 'Gym membership renewal and creatine'),
(3, 4, 799.00, '2026-11-18', 'Fiber broadband bill');

-----------------------------------------------------------------------
-- 5. ANALYTICAL & REPORTING QUERIES
-----------------------------------------------------------------------

-- Query 1: Generate monthly GST Filing Summary (CGST, SGST, and IGST split)
SELECT * FROM gst_invoice_summary;

-- Query 2: Analyze Cost of Goods Sold (COGS) and unit manufacturing cost per batch
SELECT * FROM batch_cogs;

-- Query 3: Calculate gross profit margin per product by comparing selling price to avg COGS
SELECT
    p.sku,
    p.name,
    p.selling_price,
    ROUND(AVG(bc.cost_per_unit), 2) AS avg_unit_cogs,
    ROUND(p.selling_price - AVG(bc.cost_per_unit), 2) AS gross_profit_per_unit,
    ROUND(((p.selling_price - AVG(bc.cost_per_unit)) / p.selling_price) * 100, 1) AS margin_pct
FROM products p
JOIN batch_cogs bc ON p.name = bc.product_name
GROUP BY p.id;

-- Query 4: Check current finished product inventory and raw material stock levels
SELECT sku, name, stock_quantity AS units_in_stock FROM products;

SELECT name, current_stock, unit, unit_cost
FROM raw_materials
WHERE current_stock < 50;

----------------------------------------------------------------------
-- Query 5: Summarize personal expenses by category for November 2026

SELECT
    c.name AS category,
    c.flow_type,
    COUNT(pt.id) AS transaction_count,
    SUM(pt.amount) AS total_amount
FROM personal_transactions pt
JOIN categories c ON pt.category_id = c.id
WHERE pt.transaction_date BETWEEN '2026-11-01' AND '2026-11-30'
GROUP BY c.id
ORDER BY total_amount DESC;

-- Query 6: Check updated account balances across business and personal accounts
SELECT name, account_type, balance FROM accounts;

-----------------------------------------------------------------------
-- 6. UPDATE & DELETE OPERATIONS (DEMONSTRATING DATA MAINTENANCE)
-----------------------------------------------------------------------

-- Mark Invoice INV-2026-102 as Paid once payment clears
UPDATE invoices
SET status = 'Paid'
WHERE invoice_number = 'INV-2026-102';

-- Update supplier phone number
UPDATE suppliers
SET phone = '9822099887'
WHERE name = 'Nashik ChemSupply Co.';

-- Delete an erroneous personal transaction entry
DELETE FROM personal_transactions
WHERE notes = 'Fiber broadband bill' AND amount = 799.00;
