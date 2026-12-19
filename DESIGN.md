# Design Document

By Raghavendra Nayak

Video overview: https://youtu.be/velTxM_nBa8

## Scope

The Personal Finance, GST and Small Business database is a relational SQL database. It is aimed at micro manufacturing and D2C businesses operating within India. Often self-employed entrepreneurs have difficulty in segregating their personal money from business money, as well as monitoring both component usage and their business’ per-product cost of Goods Sold (COGS). This database effectively integrates a person’s finances with a manufacturer’s stock and creates GST-aware sales invoices.

**Within the database there is information on**:
**People** – Suppliers, business to business (B2B) clients, business to consumer (B2C) clients and self-employed entrepreneur.
**Finance** – Business and personal bank accounts, cash, expenditure and revenue classifications along with personal financial activity (such as entrepreneur withdrawals).
**Manufacturing** – Components, per-component costs, stock, output product SKUs and production runs together with associated bill of materials data.
**Sales & GST** – Line-by-line sales invoices, products’ HSN tax classification, client GSTIN and state codes which identify whether a sale is intra- or inter-state in order to apply the appropriate taxation (either CGST and SGST or IGST).
**Areas not covered by this database include**:

**Wages & Staff** – Staff salaries, hours worked, Provident Fund (PF) and TDS employee-related financial computations.
**Income Tax & Accounting** – Personal income tax slabs, asset depreciation and official end-of-year account production.
**Procurement Input Tax Credit** – Computerised cross-referencing of an entrepreneur’s procurement invoice data (GSTR-2B format) to claim input tax credits in relation to their own output tax obligations.
**Warehousing & Courier** – Monitoring of stock within various warehouses and/or real-time courier delivery progress.

## Functional Requirements

- Create business and personal accounts (bank, cash and credit card). Log in different types of business and personal income and expenditure, and owner drawings. Maintain account balances using automatic processes.
- Log Suppliers and Raw Materials. Log production runs and their associated, specific bills of material. Automatically reduce raw materials stock and add to finished good stock.
- Produce GST Correct Invoices. Create B2B and B2C invoices (including GSTIN for B2B). Automatically reduce relevant finished good stock for Goods Sold. Dynamically identify applicable intrastate (CGST and SGST) and interstate (IGST) tax amounts.
- Analyse Data. Retrieve COGS at a production run level. Analyse gross profit margin by SKU. Produce personal expenditure reports by category on a monthly basis and view minimum stock notifications for both raw and finished goods.

**Outside of this functionality**:
- Automatically Import Financial Data. For example, bank, UPI or payment processor webhooks.
- File Taxes and Waybills. Automatically produce JSON documents in the correct format for government filing of GSTR-1 and/or GSTR-3B and electronically filed waybills.
- Automate Documentation. For example, generate styled invoice PDFs, print SKUs as barcodes, and email customers re payments.
- Multi Currency. Log sales and procurement in foreign currencies with exchange-rate conversions.

## Representation

### Entities

**Tables**
There are 11 tables relating to personal finances, and manufacturing and GST billing, which are as follows:

- **accounts** – details of financial accounts. An account may be of type: Business Bank, Personal Bank, Cash or Credit Card. The ‘name’ field is TEXT NOT NULL UNIQUE to avoid replication. Balance is a REAL with default value 0.0.

- **categories** – categorises personal money movements as Income, Expense or Owner Draw. Database triggers utilise this to add/subtract money from relevant accounts.

- **personal_transactions** – records personal income/expense. The amount must be greater than 0 (CHECK), and date defaults to current date in ISO-8601 TEXT format. Foreign key relationships are set to ON DELETE RESTRICT to ensure financial information is not lost through accidental deletion.

- **suppliers** – details of suppliers of raw materials. GSTIN is UNIQUE. State code is CHECKed to ensure it is a 2 digit Indian state code. Telephone numbers are stored as TEXT to maintain leading 0’s such as STD codes for landlines, and international dialling codes, avoiding any mathematical manipulation issues.

- **raw_materials** – details of materials used in manufacturing. Units are restricted to kg, liters and units. Unit cost must be non-negative. Current stock quantity is also Checked to be non-negative to avoid manufacturing using unavailable stock.

- **products** – details of products. A Stock Keeping Unit (SKU) is a TEXT NOT NULL UNIQUE code for easy identification. HSN Code is the legal Harmonised System of Nomenclature tax code. GST Rate is CHECKed to ensure it is one of India’s GST bands (0.0, 5.0, 12.0, 18.0 or 28.0). Stock quantity must also be non-negative to stop over-selling.

- **batches** – details of manufacturing batches. Batch code is UNIQUE for batch identification. Units manufactured must be greater than 0.

- **batch_materials** – a many-to-many linking table between batches and raw materials. Primary key is a combination of batch and material ID (PRIMARY KEY (batch_id, material_id)).

- **customers** – details of both business to business and business to consumer customers. GSTIN is permitted to be NULL to allow for unregistered B2C customers in retail. State code is mandatory (length = 2) to identify whether customers are local or interstate for correct application of GST.

- **invoices** – main table for sales orders. Status can only be Paid, Unpaid or Cancelled. Again, foreign keys are set to ON DELETE RESTRICT to prevent accidental deletion of invoiced customers or accounts.

- **invoice_items** – details of individual items on an invoice. Unit price and GST rate are deliberately not linked to the current values in the products table to ensure invoices cannot be changed retrospectively even if product selling prices and/or government GST rates are altered in future.

### Relationships
![Entity Relationship Diagram](<E-R DIAGRAM.jpeg>)

Below is an entity-relationship representation of the database:

**Accounts, Categories & Personal Transactions**

- An accounts entry can be related to many personal transaction entries (1:N). Similarly, a categories entry can relate to many personal transaction entries (1:N). An accounts entry can also relate to several invoice entries (1:N) to show which bank or cash account a customers’ money is paid into.

**Suppliers, Raw Materials & Manufacturing Batches**

- A suppliers entry can supply several raw material entries (1:N). A products entry can be manufactured in several batches (1:N). As batches use one or more raw material(s) and raw materials are used in several batches, the M:N relationship is broken down using a separate table called batch_materials.

**Customers, Invoices & Products**

- A customers entry can be invoiced on several invoice entries (1:N). An invoice entry can include one or more invoice item entries (1:N). Similarly, a products entry can be sold in several invoice item entries (1:N). This therefore creates an M:N relationship between invoices and products.

## Optimizations


**Views**

**In order to comply with Third Normal Form and to stop summary information becoming outdated relative to detail data, the below reporting views were implemented**:
- gst_invoice_summary – summarises invoice detail data. It intelligently divides an invoice's tax between cGST and sGST (the two components of the GST rate when customer.state_code = '27’) or alternatively applies full GST rate (iGST) when customer.state_code is not equal to '27’. This view also disregards cancelled invoices.
- batch_cogs – links together data from batches, products, batch_materials and raw_materials. From this, it then automatically derives each batch’s total cost and unit cost. Again, to prevent redundancy, no cost columns have been replicated within the original batches table.

**Triggers**

**Five AFTER INSERT and AFTER DELETE triggers ensure that a database’s stock and financial data is continuously updated**:
- add_batch_stock, deduct_raw_material and deduct_sold_stock – automatically reduce raw material stock on batch addition, increase finished goods stock for manufactured goods and decrease stock upon addition of sales detail lines. Alongside CHECK constraint validation to ensure current_stock and stock_quantity cannot be negative values, these therefore stop over-selling and batch manufacturing being undertaken where there is not enough raw material stock.
- update_personal_balance_insert and update_personal_balance_delete – automatically adjust an account’s balance either positively or negatively in response to addition or removal of personal data. As a result, an account’s balance will always accurately represent its transactional history.

**Indexes**

**Five indexes were defined to improve the efficiency of searching and linking data on small tables, without adversely affecting data entry speed**:
- idx_invoices_date and idx_personal_tx_date – facilitate fast searches by date so that GST returns can easily be prepared on a monthly basis and monthly personal expenditure analysed.
- idx_invoices_customer and idx_batches_product – allow rapid cross-referencing of foreign keys to analyse a customer’s invoicing or assess the productivity of a particular product’s manufacturing batches.
- idx_invoice_items_invoice – improves the grouping and analysis of invoice item data within the gst_invoice_summary view.

## Limitations

- Static Home State code. The ‘gst_invoice_summary’ view includes a static value of ‘27’ (Maharashtra) as the company’s home state to differentiate between intrastate (CGST + SGST) and interstate (IGST) sales. Should a company move and/or set up further GSTINs in different states then this view must be amended accordingly.
- Single unit material cost. Unlike a FIFO or LIFO system that would maintain a record of past procurement batch costs, the ‘raw_materials’ table only holds a company’s latest unit cost. Therefore if a supplier alters the cost of a material during the year and this cost is amended within a company’s records then the ‘batch_cogs’ view will retrospectively change past manufacturing batch costs to match the updated material unit price.
- Invoice cancellation re-stock. Although a product’s inventory level is automatically decreased by the invoicing process, amending the status of an invoice to ‘Cancelled’ does not automatically increase a product’s inventory level. An extra ‘AFTER UPDATE’ trigger is also needed for this to occur.
- Manual owner drawings. Currently an owner cannot directly transfer funds from a business bank account to their personal savings account using double-entry book-keeping. Instead, an owner draw must be logged manually in personal_transactions separately from business bank outflows rather than executing a single double-entry transfer between accounts.
