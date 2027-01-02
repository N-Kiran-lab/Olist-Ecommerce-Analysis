# Olist E-Commerce Analysis: PostgreSQL, Excel and Power BI

**Does the business make money cleanly? I checked 99,441 orders from start to finish. Mostly yes: 99.69% of orders with both items and a payment matched within one cent of the bill. Most of the gap, 98.35%, comes from orders that have a payment but no items.**

![Power BI overview page](Power%20BI/Screenshots/overview.png)

[Watch the 2-minute video, with voiceover and captions](https://kirankandaalam.github.io/projects/olist-ecommerce-analysis/)

## The problem

An online marketplace wants to know whether the money customers paid matches what was billed, how people pay, and whether late deliveries go with poor reviews. Managers also want one place to check this, without asking an analyst every time.

## What I found

|Finding|Result|
|-|-|
|Orders / customers analysed|99,441 / 96,096 (September 2016 to October 2018)|
|Paid vs billed|R$16,008,872.12 paid against R$15,843,553.24 billed: a gap of R$165,318.88|
|Orders that match|98,362 of 98,665 orders with both items and a payment (99.69%), within R$0.01|
|Orders that do not match|1,079: 775 paid with no items, 264 overpaid, 39 underpaid, 1 billed with no payment|
|The biggest part of the gap|Paid with no items: R$162,591.95 (98.35%). 603 of these orders are unavailable, 164 canceled, 8 other|
|What an order is worth|R$159.86 average paid per delivered order, but half are R$105.28 or less|
|How people pay|Credit card 78.34%, boleto 17.92%, voucher 2.37%, debit card 1.36% of payment value|
|Pricier orders use more instalments|2.06 on average up to R$50, 7.22 over R$500 (credit card)|
|Instalment-financed sales|32.56% of card value is on 7 or more instalments|
|Overpayment and instalments|7.38% overpaid on 11+ instalments (24 of 325) against 0.01% on one (orders with one card payment). Consistent with an instalment charge|
|Late deliveries|6,534 of 96,470 delivered orders arrived after the promised date (6.77%)|
|Late orders score lower|4.28 stars on time, 2.26 stars late|
|Returned for another order|2,801 of 93,358 customers (3.00%)|
|Payments, January to August|2018 was 137.0% higher than 2017|
|Top categories by item sales|health_beauty R$1.26M, watches_gifts R$1.21M, bed_bath_table R$1.04M|

**What I'd do:** check first whether the payments on the 775 orders with no items were refunded, then confirm what the extra amount on high-instalment orders is, and look into late deliveries, since those orders get much lower reviews.

## The dashboard

|Overview|Money check|
|-|-|
|![Overview](Power%20BI/Screenshots/overview.png)|![Money check](Power%20BI/Screenshots/money_check.png)|

## How I built it

Three tools, one pipeline: raw CSV to a checked dashboard.

1. **PostgreSQL:** loaded seven raw CSV files into text-only staging tables, then moved the data into typed clean tables with primary keys, foreign keys and CHECK rules. Built 17 pass/fail checks and measured 11 data quirks. Added report views (one date table, three fact views) and a refresh function.
2. **Excel:** built a workbook with an interactive dashboard (four dropdown filters, six KPI cards, six charts), a KPI summary, SUMIFS analysis tables and a pivot table. A validation sheet compares Excel to PostgreSQL. All 28 checks match.
3. **Power BI:** loaded the data from PostgreSQL, built a model with a date table and relationships, wrote DAX measures and made a two-page interactive dashboard with page buttons. Key figures were checked against the SQL results.

![Olist pipeline: raw CSV files to checked dashboards](Diagrams/olist_pipeline.png)

Seven raw files become typed clean tables. 17 pass/fail checks and 11 measured quirks run before the report views, and Power BI reads those views from PostgreSQL.

### Behind the scenes

|Excel: interactive dashboard (dropdown filters)|Excel: validation check (all 28 checks pass)|
|-|-|
|![Excel dashboard](Excel/01_dashboard_excel.png)|![Excel validation check](Excel/02_validation_check_excel.png)|

## Skills I used

* **PostgreSQL:** table design, CSV import, validation and cleaning, primary and foreign keys, CHECK rules, joins, GROUP BY, CASE, CTEs, window functions, DISTINCT ON, views, PL/pgSQL.
* **Excel:** SUMIFS, INDEX/MATCH, IFERROR, dropdown filters (data validation), helper sheets, pivot tables, charts, validation checks.
* **Power BI:** Power Query, data modelling (date table, relationships), DAX measures (match share, late share, returning customers, year-on-year growth), KPI cards, slicers, page navigation buttons, custom formatting.

## What is in this repository

```
Data/       the seven raw CSV files (the starting point)
Clean/      the six clean tables as CSV files, exported from PostgreSQL
SQL/        olist_analysis.sql (the whole pipeline, run top to bottom)
Excel/      Olist_Analysis.xlsx and its screenshots
Power BI/   Olist_Analysis.pbip (with its report and model folders) and Screenshots/
```

|Where in `olist_analysis.sql`|What it does|
|-|-|
|Section 1|Raw tables (all text) and the CSV import|
|Section 2|Typed clean tables, keys and rules|
|Section 3|17 pass/fail checks and 11 measured quirks|
|Section 4|Report views: date table, orders, items, payments|
|Section 5|`refresh_all()`: reloads the clean tables and stops if something is wrong|

## The data

**99,441 orders, 112,650 order items, 103,886 payments, 100,000 reviews, 99,441 customer records and 32,951 products**, plus a table of 71 category names in English. Money is in Brazilian reais (R$).

## How to refresh the report

New data arrives? You don't have to start over. Reload, check, read.

> **Repeatable, not scheduled.** You press the button yourself. Nothing runs on its own, and you refresh Power BI yourself too.

![Olist refresh flow](Diagrams/olist_refresh.png)

Run `olist_analysis.sql`. If it ends with `REFRESH OK`, refresh Power BI. If it errors, type `ROLLBACK;` and the old data stays. The Excel workbook and the `Clean/` files are saved copies and do not change.

1. **Replace the files.** Save the new CSV files in `Data/` with the same names.
2. **Run the SQL file** in pgAdmin's PSQL Tool, on a database named `Olist`:

```
\cd 'C:/path/to/this/folder'
\i SQL/olist_analysis.sql
```

3. **Read the answer.** `REFRESH OK` means it worked. If you see an error, type `ROLLBACK;` and the old data stays as it was.
4. **Refresh Power BI.** Open `Power BI/Olist_Analysis.pbip` and click Refresh.

The Excel workbook and the files in `Clean/` are saved copies, so they do not change with a refresh.

## Does it work?

Yes. Each test was rolled back, so the real data stayed safe:

* **Data checks:** all 17 passed on the full data.
* **Older data:** removed the 2018 orders. The refresh printed `REFRESH OK` with 45,430 orders.
* **Full data again:** 99,441 orders and R$16,008,872.12 paid.
* **Bad data:** a repeated order, an item with no order, a review score of 9, text in a money column and an empty orders table each stopped the refresh.
* **Power BI:** cards and tables matched the SQL results.

A successful refresh on the original data:

![Refresh finished with REFRESH OK](SQL/Refresh.png)

## Data

[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/olistbr/brazilian-ecommerce), licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/).

## Contact

N Kiran | www.linkedin.com/in/n-kiran-81b9ba2ab | [kirankandaalam@gmail.com](https://mail.google.com/mail/?view=cm&fs=1&to=kirankandaalam@gmail.com)
