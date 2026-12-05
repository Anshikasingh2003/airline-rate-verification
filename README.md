# Airline Rate Verification & Revenue Leakage Analysis

End-to-end BI audit pipeline: **SQL Server + Power Query + Power BI**.
Verifies 15,400 cargo MIS charge lines against 45 airline agreements (3,261
contracted rates), quantifies revenue leakage and over-billing, and reports
exceptions down to transaction level.

![Executive Summary](07_Screenshots/1_Executive_Summary.png)

## Folder structure

```
01_Raw_Data/                 10 source tables (Excel) + CSV_for_SQL/ + MIS_Monthly_Files/
02_SQL_Server/               Scripts 01-06: database, staging, load, cleaning,
                             rate-matching engine, star-schema + validation
03_Power_Query/              Full M implementation of the 14 transformation steps
04_Power_BI/                 Data model, DAX measures, dashboard build guide +
                             as-built record of the 6 report pages
07_Screenshots/              Dashboard page images (one per report page)
Dashboard_Report.pdf         All six pages exported from Power BI, as a PDF
```

## Headline results (period Jan-Jun 2026, INR)

| Metric | Value |
|---|---|
| Transactions processed | 15,400 (8,300 import / 7,100 export) |
| Valid after cleansing | 15,345 (55 rejected) |
| Total MIS charges | 1,47,24,663 |
| Expected per agreements | 1,46,45,673 |
| Rate accuracy | 95.01% |
| Mismatched transactions | 766 |
| Potential revenue leakage | 1,19,191 |
| Over-billed amount | 1,98,311 |

## Quick start

1. Run `02_SQL_Server` scripts 01 to 06 in SSMS, in order (set your CSV path in 03).
2. Script 06 prints the reconciliation summary; compare it with the headline
   figures above.
3. Power BI Desktop: Get Data > SQL Server > `AirlineRateVerification`, load the
   `dwh` views, then follow `04_Power_BI` for model, DAX and the 6 report pages.
4. Or open `Airline_Rate_Verification.pbix` directly and click Refresh.

## Report pages

Six pages, each answering one question. Full report also available as a PDF:
[Dashboard_Report.pdf](Dashboard_Report.pdf).

### 2. Airline Performance
Which airlines bill us wrong, and by how much. Gulf Air tops the leakage list
at 9,374 INR, followed by British Airways (8,181) and Jazeera Airways (6,813).
Rate accuracy runs from 90.1% (Virgin Atlantic) to 96.8% (Malaysia Airlines).

![Airline Performance](07_Screenshots/2_Airline_Performance.png)

### 3. Import vs Export
Whether the problem sits on the import side or the export side. Export carries
the larger share of the leakage, 67,769 INR against 51,423 INR on import.

![Import vs Export](07_Screenshots/3_Import_vs_Export.png)

### 4. Service Analysis
Which service lines misbill, with drill-down from category to individual
service. Documentation charges are 100% accurate; handling is the problem area
at 92.20% accuracy and 70,232 INR of net variance, most of it from Dangerous
Goods Handling (47,968 INR).

![Service Analysis](07_Screenshots/4_Service_Analysis.png)

### 5. Weight Slab Analysis
Whether the error grows with consignment weight. Net variance climbs steadily
from the 0-45 kg slab up to 1000+ kg, while the leakage itself concentrates in
the 100-500 kg band (83,369 INR of the 119,191 total). That pattern points at
slab-boundary and minimum-charge handling rather than random keying errors.

![Weight Slab Analysis](07_Screenshots/5_Weight_Slab_Analysis.png)

### 6. Exception Report
The transaction-level list an auditor works from: 766 mismatched transactions,
the 55 rejected rows broken down by reason, and slicers for airline, month and
variance status.

![Exception Report](07_Screenshots/6_Exception_Report.png)

Right-click an airline on page 2, or a service on page 4, and drill through to
page 6 filtered to that airline or service.

## Validation

Every figure above was computed three separate ways and all three agree to the
paisa: an independent Python reference built straight off the raw CSVs, the SQL
Server output of script 06, and a DAX `EVALUATE ROW(...)` query run inside the
Power BI model. Nothing is hand-adjusted; run the scripts on the raw files and
the same numbers come back.
