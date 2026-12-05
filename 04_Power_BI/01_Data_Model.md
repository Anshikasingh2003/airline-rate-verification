# Power BI Data Model — Star Schema

**Reporting currency:** INR. **Grain of the main fact:** one row per MIS transaction line.

## Tables to load

| Table | Type | Grain / Notes |
|---|---|---|
| `Fact_Rate_Variance` | Fact | One row per transaction, with MIS charge, expected charge and variance (all INR) |
| `Fact_Agreement_Rates` | Fact (supporting) | Contracted rate card — one row per rate slab; used for rate-card analysis |
| `Dim_Airline` | Dimension | 45 airlines |
| `Dim_Service` | Dimension | 12 services |
| `Dim_Airport` | Dimension | 51 airports (role-playing: Origin & Destination) |
| `Dim_Date` | Dimension | Calendar 2025–2026, marked as Date table |
| `Dim_Currency` | Dimension | Transaction currencies |
| `Dim_Shipment_Type` | Dimension | Import / Export |
| `Error_Records` | Audit (no relationships) | Rejected rows for the Exception page |

## Relationships (all single-direction, 1 → *)

| From (dim, 1) | To (fact, *) | Column | Active? |
|---|---|---|---|
| `Dim_Airline[Airline_ID]` | `Fact_Rate_Variance[Airline_ID]` | Airline_ID | Yes |
| `Dim_Service[Service_Code]` | `Fact_Rate_Variance[Service_Code]` | Service_Code | Yes |
| `Dim_Date[Date]` | `Fact_Rate_Variance[Txn_Date]` | Date | Yes |
| `Dim_Shipment_Type[Shipment_Type]` | `Fact_Rate_Variance[Shipment_Type]` | Shipment_Type | Yes |
| `Dim_Currency[Currency_Code]` | `Fact_Rate_Variance[Currency]` | Currency | Yes |
| `Dim_Airport[Airport_Code]` | `Fact_Rate_Variance[Origin]` | Origin | Yes |
| `Dim_Airport[Airport_Code]` | `Fact_Rate_Variance[Destination]` | Destination | **No** (inactive — use `USERELATIONSHIP` when slicing by destination) |
| `Dim_Airline[Airline_ID]` | `Fact_Agreement_Rates[Airline_ID]` | Airline_ID | Yes |
| `Dim_Service[Service_Code]` | `Fact_Agreement_Rates[Service_Code]` | Service_Code | Yes |

**Do NOT** connect the two fact tables to each other directly. They share dimensions (Dim_Airline, Dim_Service) but have different grains — let the shared dimensions filter both.

## Setup steps in Power BI
1. Model view → create the relationships above.
2. Select `Dim_Date` → **Mark as date table** → `Date`.
3. For the second airport role, keep Destination relationship inactive; the
   destination measures use `USERELATIONSHIP` (see DAX file).
4. Hide key columns (IDs, codes) from report view to keep the field list clean.

```
                 ┌───────────────┐
                 │   Dim_Date    │
                 └──────┬────────┘
   ┌───────────┐       │        ┌─────────────────┐
   │Dim_Airline├───────┤        │ Dim_Shipment_Type│
   └─────┬─────┘  ┌─────▼──────┐└────────┬─────────┘
         └───────►│Fact_Rate_  │◄────────┘
   ┌───────────┐  │ Variance   │  ┌──────────────┐
   │Dim_Service├─►│            │◄─┤ Dim_Currency │
   └─────┬─────┘  └─────▲──────┘  └──────────────┘
         │              │ (Origin active /
   ┌─────▼──────┐       │  Destination inactive)
   │Dim_Airport ├───────┘
   └────────────┘
```
