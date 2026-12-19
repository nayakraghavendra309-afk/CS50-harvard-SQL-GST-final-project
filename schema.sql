-- In this SQL file, write (and comment!) the schema of your database, including the CREATE TABLE, CREATE INDEX, CREATE VIEW, etc. statements that compose it

-- CS50 SQL FINAL PROJECT: PERSONAL FINANCE, GST & SMALL BUSINESS LEDGER


PRAGMA foreign_keys = ON;

----------------------------------------
-- 1. BUSINESS & PERSONAL ACCOUNTS


CREATE TABLE accounts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE,
    account_type TEXT NOT NULL CHECK (account_type IN ('Business Bank', 'Personal Bank', 'Cash', 'Credit Card')),
    balance REAL NOT NULL DEFAULT 0.0
);

CREATE TABLE categories (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE,
    flow_type TEXT NOT NULL CHECK (flow_type IN ('Income', 'Expense', 'Owner Draw'))
);

CREATE TABLE personal_transactions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    account_id INTEGER NOT NULL,
    category_id INTEGER NOT NULL,
    amount REAL NOT NULL CHECK (amount > 0),
    transaction_date TEXT NOT NULL DEFAULT CURRENT_DATE,
    notes TEXT,
    FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT,
    FOREIGN KEY (category_id) REFERENCES categories(id) ON DELETE RESTRICT
);

-------------------------------------------
-- 2. SUPPLIERS, RAW MATERIALS & INVENTORY


CREATE TABLE suppliers (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    gstin TEXT UNIQUE,
    state_code TEXT NOT NULL CHECK (length(state_code) = 2),
    phone TEXT
);

CREATE TABLE raw_materials (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    supplier_id INTEGER NOT NULL,
    name TEXT NOT NULL UNIQUE,
    unit TEXT NOT NULL CHECK (unit IN ('kg', 'liters', 'units')),
    unit_cost REAL NOT NULL CHECK (unit_cost >= 0),
    current_stock REAL NOT NULL DEFAULT 0.0 CHECK (current_stock >= 0),
    FOREIGN KEY (supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT
);

----------------------------------------
-- 3. PRODUCTS & BATCH MANUFACTURING


CREATE TABLE products (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    sku TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    hsn_code TEXT NOT NULL,
    gst_rate REAL NOT NULL CHECK (gst_rate IN (0.0, 5.0, 12.0, 18.0, 28.0)),
    selling_price REAL NOT NULL CHECK (selling_price > 0),
    stock_quantity INTEGER NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0)
);

CREATE TABLE batches (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    product_id INTEGER NOT NULL,
    batch_code TEXT NOT NULL UNIQUE,
    units_produced INTEGER NOT NULL CHECK (units_produced > 0),
    production_date TEXT NOT NULL DEFAULT CURRENT_DATE,
    FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT
);

CREATE TABLE batch_materials (
    batch_id INTEGER NOT NULL,
    material_id INTEGER NOT NULL,
    quantity_used REAL NOT NULL CHECK (quantity_used > 0),
    PRIMARY KEY (batch_id, material_id),
    FOREIGN KEY (batch_id) REFERENCES batches(id) ON DELETE CASCADE,
    FOREIGN KEY (material_id) REFERENCES raw_materials(id) ON DELETE RESTRICT
);

----------------------------------------
-- 4. CUSTOMERS & GST INVOICING


CREATE TABLE customers (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    gstin TEXT,
    state_code TEXT NOT NULL CHECK (length(state_code) = 2),
    email TEXT
);

CREATE TABLE invoices (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    invoice_number TEXT NOT NULL UNIQUE,
    customer_id INTEGER NOT NULL,
    account_id INTEGER NOT NULL,
    invoice_date TEXT NOT NULL DEFAULT CURRENT_DATE,
    status TEXT NOT NULL DEFAULT 'Unpaid' CHECK (status IN ('Paid', 'Unpaid', 'Cancelled')),
    FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE RESTRICT,
    FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE RESTRICT
);

CREATE TABLE invoice_items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    invoice_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price REAL NOT NULL CHECK (unit_price > 0),
    gst_rate REAL NOT NULL,
    FOREIGN KEY (invoice_id) REFERENCES invoices(id) ON DELETE CASCADE,
    FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT
);

--------------------------------------------------------------------------------
-- 5. TRIGGERS FOR AUTOMATED INVENTORY & LEDGER UPDATES

--------------------------------------------------------------------------------
-- Increase finished goods stock when a production batch is recorded
CREATE TRIGGER add_batch_stock
AFTER INSERT ON batches
BEGIN
    UPDATE products
    SET stock_quantity = stock_quantity + NEW.units_produced
    WHERE id = NEW.product_id;
END;

-- Deduct raw materials when assigned to a production batch
CREATE TRIGGER deduct_raw_material
AFTER INSERT ON batch_materials
BEGIN
    UPDATE raw_materials
    SET current_stock = current_stock - NEW.quantity_used
    WHERE id = NEW.material_id;
END;

-- Deduct finished product stock when sold on an invoice
CREATE TRIGGER deduct_sold_stock
AFTER INSERT ON invoice_items
BEGIN
    UPDATE products
    SET stock_quantity = stock_quantity - NEW.quantity
    WHERE id = NEW.product_id;
END;

-- Update account balance when a personal transaction is inserted
CREATE TRIGGER update_personal_balance_insert
AFTER INSERT ON personal_transactions
BEGIN
    UPDATE accounts
    SET balance = balance + (
        CASE
            WHEN (SELECT flow_type FROM categories WHERE id = NEW.category_id) = 'Income' THEN NEW.amount
            ELSE -NEW.amount
        END
    )
    WHERE id = NEW.account_id;
END;

-- Reverse account balance adjustment when a personal transaction is deleted
CREATE TRIGGER update_personal_balance_delete
AFTER DELETE ON personal_transactions
BEGIN
    UPDATE accounts
    SET balance = balance - (
        CASE
            WHEN (SELECT flow_type FROM categories WHERE id = OLD.category_id) = 'Income' THEN OLD.amount
            ELSE -OLD.amount
        END
    )
    WHERE id = OLD.account_id;
END;

--------------------------------------------------------------------------------
-- 6. VIEWS FOR GST REPORTING & PROFITABILITY (3NF COMPLIANT)


-- Dynamically splits GST into CGST/SGST (intra-state '27') vs IGST (inter-state)
CREATE VIEW gst_invoice_summary AS
SELECT
    i.invoice_number,
    i.invoice_date,
    c.name AS customer_name,
    c.gstin,
    c.state_code,
    ROUND(SUM(ii.quantity * ii.unit_price), 2) AS taxable_value,
    ROUND(SUM(CASE WHEN c.state_code = '27' THEN (ii.quantity * ii.unit_price * (ii.gst_rate / 200.0)) ELSE 0 END), 2) AS cgst,
    ROUND(SUM(CASE WHEN c.state_code = '27' THEN (ii.quantity * ii.unit_price * (ii.gst_rate / 200.0)) ELSE 0 END), 2) AS sgst,
    ROUND(SUM(CASE WHEN c.state_code != '27' THEN (ii.quantity * ii.unit_price * (ii.gst_rate / 100.0)) ELSE 0 END), 2) AS igst,
    ROUND(SUM(ii.quantity * ii.unit_price * (1 + ii.gst_rate / 100.0)), 2) AS grand_total
FROM invoices i
JOIN customers c ON i.customer_id = c.id
JOIN invoice_items ii ON i.id = ii.invoice_id
WHERE i.status != 'Cancelled'
GROUP BY i.id;

-- Calculates total batch cost and per-unit Cost of Goods Sold (COGS)
CREATE VIEW batch_cogs AS
SELECT
    b.id AS batch_id,
    b.batch_code,
    p.name AS product_name,
    b.units_produced,
    ROUND(SUM(bm.quantity_used * rm.unit_cost), 2) AS total_batch_cost,
    ROUND(SUM(bm.quantity_used * rm.unit_cost) / b.units_produced, 2) AS cost_per_unit
FROM batches b
JOIN products p ON b.product_id = p.id
JOIN batch_materials bm ON b.id = bm.batch_id
JOIN raw_materials rm ON bm.material_id = rm.id
GROUP BY b.id;

----------------------------------------
-- 7. INDEXES FOR QUERY OPTIMIZATION


CREATE INDEX idx_invoices_date ON invoices(invoice_date);
CREATE INDEX idx_invoices_customer ON invoices(customer_id);
CREATE INDEX idx_personal_tx_date ON personal_transactions(transaction_date);
CREATE INDEX idx_batches_product ON batches(product_id);
CREATE INDEX idx_invoice_items_invoice ON invoice_items(invoice_id);
