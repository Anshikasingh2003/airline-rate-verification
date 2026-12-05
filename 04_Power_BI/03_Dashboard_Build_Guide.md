# Power BI Dashboard — Page-by-Page Build Guide

6 report pages. For each: the visuals, the fields, and the measures to drop in.
Use a consistent theme (View → Themes), a slicer panel on the left (Date,
Airline, Shipment Type, Service Category), and INR formatting (thousands
separator, 0 decimals) on all amount measures.

---

## Page 1 — Executive Summary
**Goal:** one-screen health check of billing vs agreements.

- **KPI cards (top row):**
  - `Total MIS Charges`
  - `Expected Agreement Charges`
  - `Total Rate Variance`
  - `Rate Accuracy %` (big card, conditional colour: green ≥ 98%, amber 95–98%, red < 95%)
  - `Potential Revenue Leakage`
- **Donut / pie:** `Transaction Count` by `Variance_Status` (Match / Undercharged / Overcharged).
- **Line chart:** `Total MIS Charges` and `Expected Agreement Charges` by `Dim_Date[Month_Year]`.
- **Column chart:** `Potential Revenue Leakage` by `Dim_Date[Month_Year]`.
- **Slicers:** Month_Year, Shipment_Type.

---

## Page 2 — Airline Performance
**Goal:** which airlines drive mismatches / leakage.

- **Table / matrix:** rows = `Dim_Airline[Airline_Name]`; values =
  `Transaction Count`, `Total MIS Charges`, `Expected Agreement Charges`,
  `Total Rate Variance`, `Rate Accuracy %`, `Potential Revenue Leakage`,
  `Airline-wise Variance %`. Sort by `Potential Revenue Leakage` desc.
  Add data bars / colour scale on `Rate Accuracy %`.
- **Bar chart:** Top 10 airlines by `Potential Revenue Leakage`
  (Airline_Name on axis, filter Top N = 10 by the measure).
- **Scatter:** `Transaction Count` (x) vs `Airline-wise Variance %` (y),
  bubble = `Potential Revenue Leakage`, legend = `Dim_Airline[Country]`.
- **Slicer:** `Dim_Airline[Contract_Status]`, `Country`.

---

## Page 3 — Import vs Export
**Goal:** compare the two shipment streams.

- **Clustered column:** `Total MIS Charges` and `Expected Agreement Charges`
  by `Shipment_Type`.
- **Cards (×2, one per stream using a slicer or small multiples):**
  `Rate Accuracy %`, `Potential Revenue Leakage`.
- **100% stacked bar:** `Transaction Count` by `Shipment_Type` broken by `Variance_Status`.
- **Line:** `Total Rate Variance` by `Month_Year`, legend = `Shipment_Type`.

---

## Page 4 — Service Analysis
**Goal:** which services (handling / screening / documentation) misbill.

- **Matrix:** rows = `Dim_Service[Service_Category]` → `Service_Name`;
  values = `Transaction Count`, `Total Rate Variance`, `Rate Accuracy %`,
  `Potential Revenue Leakage`.
- **Treemap:** `Potential Revenue Leakage` by `Service_Name`.
- **Column:** `Rate Accuracy %` by `Service_Category`.
- **Slicer:** `Dim_Service[Charge_Basis]` (Per KG / Per AWB / Fixed).

---

## Page 5 — Weight Slab Analysis
**Goal:** expose rate differences across weight bands.
*(Add a calculated column on Fact_Rate_Variance for the slab label.)*

```
Weight_Slab =
SWITCH ( TRUE(),
  Fact_Rate_Variance[Chargeable_Weight] <= 45,   "0-45",
  Fact_Rate_Variance[Chargeable_Weight] <= 100,  "45-100",
  Fact_Rate_Variance[Chargeable_Weight] <= 250,  "100-250",
  Fact_Rate_Variance[Chargeable_Weight] <= 500,  "250-500",
  Fact_Rate_Variance[Chargeable_Weight] <= 1000, "500-1000",
  "1000+" )
```
- **Column:** `Total Rate Variance` by `Weight_Slab`.
- **Column:** `Rate Accuracy %` by `Weight_Slab`.
- **Matrix:** rows = `Weight_Slab`; columns = `Shipment_Type`; value = `Potential Revenue Leakage`.
- **Line:** `Avg Variance per Mismatch` by `Weight_Slab`.

---

## Page 6 — Exception Report (transaction-level)
**Goal:** the drill-down an auditor actually works from.

- **Table (main):** `Transaction_ID`, `AWB_Clean`, `Dim_Airline[Airline_Name]`,
  `Service_Code`, `Shipment_Type`, `Chargeable_Weight`, `Currency`,
  `Rate_Charged`, `Agreed_Rate`, `MIS_Charge_INR`, `Expected_Charge_INR`,
  `Rate_Variance_INR`, `Variance_Status`. Filter `Is_Mismatch = 1`.
  Conditional format `Rate_Variance_INR` (red negative / green positive).
- **Card:** `Mismatch Transaction Count`, `Rejected Records`.
- **Second table (Data Quality):** from `Error_Records` —
  `Transaction_ID`, `Error_Reason`, count by `Error_Reason`.
- **Slicers:** `Variance_Status`, `Dim_Airline[Airline_Name]`, `Month_Year`.
- Enable **drill-through** from other pages (Airline, Service) into this page,
  filtered by the selected airline/service.

---

### Finishing touches that make it look senior
- Add a **title bar** with the company name and a refresh-date card:
  `Last Refresh = "Data as of " & FORMAT ( MAX ( Dim_Date[Date] ), "dd-MMM-yyyy" )`.
- Consistent fonts/colours (one theme file).
- Tooltips: create a tooltip page showing variance breakdown on hover.
- A **"How to read this report"** text box on Page 1.
- Bookmarks + buttons for a reset-filters action.

---

## AS-BUILT RECORD — Airline_Rate_Verification.pbix

The report file shipped with this project contains six pages, built exactly as
described below. Figures quoted here tie to the SQL output of
`02_SQL_Server/06_Model_And_Validation.sql`, which lists the expected values in
its closing comment.

### Model additions made inside Power BI
Two calculated columns were added to `Fact_Rate_Variance`:

```
Weight_Slab =
SWITCH ( TRUE(),
  Fact_Rate_Variance[Chargeable_Weight] <= 45,   "0-45",
  Fact_Rate_Variance[Chargeable_Weight] <= 100,  "45-100",
  Fact_Rate_Variance[Chargeable_Weight] <= 250,  "100-250",
  Fact_Rate_Variance[Chargeable_Weight] <= 500,  "250-500",
  Fact_Rate_Variance[Chargeable_Weight] <= 1000, "500-1000",
  "1000+" )

Weight_Slab_Sort =
SWITCH ( TRUE(),
  Fact_Rate_Variance[Chargeable_Weight] <= 45,   1,
  Fact_Rate_Variance[Chargeable_Weight] <= 100,  2,
  Fact_Rate_Variance[Chargeable_Weight] <= 250,  3,
  Fact_Rate_Variance[Chargeable_Weight] <= 500,  4,
  Fact_Rate_Variance[Chargeable_Weight] <= 1000, 5,
  6 )
```

`Weight_Slab` is then set to **Sort by column → Weight_Slab_Sort**, so the slab
labels read 0-45 → 1000+ instead of alphabetically. `Weight_Slab_Sort` is driven
off `Chargeable_Weight`, **not** off `Weight_Slab` — sorting a column by a column
that is itself derived from it raises a circular-dependency error in Power BI.
`Weight_Slab_Sort` is hidden from report view.

All 20 measures in `02_DAX_Measures.txt` are in the model. They were added in one
pass through the **DAX query view**: the whole file was pasted as a single
`DEFINE MEASURE ...` block and committed with **Update model with changes**.

### Page-by-page as built

| # | Page | Visuals |
|---|------|---------|
| 1 | Executive Summary | 5 KPI cards (Total MIS Charges 14.72M, Expected Agreement Charges 14.65M, Total Rate Variance 78.99K, Rate Accuracy % 95.01%, Potential Revenue Leakage 119.19K); line chart MIS vs Expected by Month_Year; donut Transaction Count by Variance_Status; column Potential Revenue Leakage by Month_Year |
| 2 | Airline Performance | Table by Airline_Name (Transaction Count, Total MIS Charges, Total Rate Variance, Rate Accuracy %, Potential Revenue Leakage); bar chart Potential Revenue Leakage by Airline_Name |
| 3 | Import vs Export | Clustered column MIS vs Expected by Shipment_Type; 100% stacked bar Transaction Count by Shipment_Type and Variance_Status; line Total Rate Variance by Month_Year and Shipment_Type |
| 4 | Service Analysis | Matrix Service_Category → Service_Name with drill-down; treemap Potential Revenue Leakage by Service_Name; column Rate Accuracy % by Service_Category |
| 5 | Weight Slab Analysis | Column Total Rate Variance by Weight_Slab; column Rate Accuracy % by Weight_Slab; matrix Weight_Slab × Shipment_Type = Potential Revenue Leakage (grand total 119,191.07) |
| 6 | Exception Report | Cards Mismatched Transactions (766) and Rejected Records (55); detail table of exception rows filtered to Variance_Status in {Overcharged, Undercharged (Leakage)}; Data Quality table — Rejected Records by Error_Reason; slicers Airline_Name, Month_Year, Variance_Status |

The Exception Report page uses a **visual-level filter** on `Variance_Status`
rather than a filter on `Is_Mismatch`, which keeps the two exception buckets
selectable and self-documenting: Overcharged 462 + Undercharged 304 = 766.

### Data-quality split behind the 55 rejected rows

| Error_Reason | Rows |
|---|---|
| Invalid / missing date | 9 |
| Invalid service code | 10 |
| Invalid weight | 15 |
| Missing AWB | 15 |
| Negative charge | 6 |
| **Total** | **55** |

### Interview note on the cards
Clicking a row in the exception table cross-highlights the cards above it, so
`Mismatched Transactions` drops to the count for that row. That is Power BI's
default cross-filter behaviour, not a broken measure — clear the row selection
(click the selected row again) to restore 766. Use **Format → Edit interactions**
if the cards should ignore the table instead.

### Drill-through (live in the .pbix)

The Exception Report page carries two drill-through fields, both set to
"Used as category":

- `Dim_Airline[Airline_Name]`
- `Dim_Service[Service_Name]`

So right-clicking any airline on **Airline Performance**, or any service tile on
**Service Analysis**, offers *Drill through → Exception Report* and lands on the
exception list already filtered to that airline or service. Power BI's back
button sits at the top-left of the page and returns to the source page.

Checked end to end: Gulf Air drills through to 26 mismatched transactions
(AWB prefix 072, Airline_Code GF), and Dangerous Goods Handling drills through
to 98. With no drill-through applied the page reads 766, which is the figure in
the validation summary.

Two things worth knowing when you edit this page:

1. A drill-through field added to the well keeps whatever value the last
   drill-through set, and the page back button does not always reset it. If the
   card reads a small number when you open the page cold, clear the value on the
   filter card — or remove the field from the well and drag it back, which
   resets it to *(All)*.
2. In Desktop's edit view, buttons need **Ctrl + click** to fire; a plain click
   just selects the button.
