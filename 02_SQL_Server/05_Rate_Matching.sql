/*===========================================================================
  FILE    : 05_Rate_Matching.sql
  PURPOSE : The core business logic. Match each valid transaction to its
            applicable agreement rate on Airline + Service + Shipment Type +
            Weight Slab + Effective Date, compute the EXPECTED charge (with
            minimum/maximum rules), convert currencies to INR, and compute the
            rate variance and exception category.
  COVERS  : Power Query steps 9-13 (merge rates, multi-condition match,
            expected-charge calc, currency conversion, mismatch flags).

  BUSINESS RULE: never join on Airline_ID alone. One airline has multiple
                 agreements / services / weight slabs / effective periods -
                 the match must respect every applicable condition.
===========================================================================*/
USE AirlineRateVerification;
GO

IF OBJECT_ID('dwh.vw_Fact_Rate_Variance') IS NOT NULL DROP VIEW dwh.vw_Fact_Rate_Variance;
GO
CREATE VIEW dwh.vw_Fact_Rate_Variance
AS
WITH matched AS (
    SELECT
        t.Transaction_ID, t.AWB_Clean, t.Airline_ID, t.Airline_Code,
        t.Service_Code, t.Shipment_Type, t.Cargo_Type,
        t.Origin, t.Destination, t.Txn_Date,
        t.Gross_Weight, t.Chargeable_Weight, t.Currency,
        t.Rate_Charged, t.Total_Charge,
        ar.Rate_ID, ar.Agreement_ID, ar.Agreed_Rate, ar.Rate_Basis,
        ar.Minimum_Charge, ar.Maximum_Charge,
        ar.Weight_From, ar.Weight_To,
        -- exchange rate to INR on the transaction date (nearest earlier day)
        CASE WHEN t.Currency = 'INR' THEN 1.0
             ELSE (SELECT TOP 1 x.Exchange_Rate
                   FROM stg.Currency_Exchange_Rates x
                   WHERE x.Currency_Code = t.Currency
                     AND x.Exchange_Date <= t.Txn_Date
                   ORDER BY x.Exchange_Date DESC)
        END AS FX_Rate
    FROM dwh.vw_Transactions_Valid t
    OUTER APPLY (
        SELECT TOP 1 ar.*
        FROM stg.Airline_Agreement_Rates ar
        WHERE ar.Airline_ID    = t.Airline_ID
          AND ar.Service_Code  = t.Service_Code
          AND ar.Shipment_Type = t.Shipment_Type
          AND t.Txn_Date BETWEEN ar.Rate_Effective_From AND ar.Rate_Effective_To
          AND ( (ar.Rate_Basis = 'Per KG'
                 AND t.Chargeable_Weight >  ar.Weight_From
                 AND t.Chargeable_Weight <= ar.Weight_To)
                OR ar.Rate_Basis <> 'Per KG' )
        ORDER BY ar.Rate_Effective_From DESC, ar.Weight_From DESC
    ) ar
),
calc AS (
    SELECT m.*,
        -- expected charge in the RATE currency (apply min then max)
        CAST(
          CASE WHEN mx.capped > m.Maximum_Charge AND m.Maximum_Charge > 0
               THEN m.Maximum_Charge ELSE mx.capped END
          AS DECIMAL(16,2)) AS Expected_Charge_RateCur
    FROM matched m
    CROSS APPLY (SELECT base =
          CASE WHEN m.Rate_Basis = 'Per KG'
               THEN m.Agreed_Rate * m.Chargeable_Weight
               ELSE m.Agreed_Rate END) b
    CROSS APPLY (SELECT capped =
          CASE WHEN b.base < m.Minimum_Charge THEN m.Minimum_Charge
               ELSE b.base END) mx
)
SELECT
    Transaction_ID, AWB_Clean, Airline_ID, Airline_Code,
    Service_Code, Shipment_Type, Cargo_Type, Origin, Destination,
    Txn_Date, Gross_Weight, Chargeable_Weight, Currency,
    Rate_Charged, Agreed_Rate, Rate_Basis,
    Rate_ID, Agreement_ID,
    FX_Rate,
    -- amounts converted to INR (base reporting currency).
    -- variance = rounded MIS INR minus rounded Expected INR, so the figures
    -- reconcile exactly with the Python-computed validation reference.
    inr.MIS_Charge_INR,
    inr.Expected_Charge_INR,
    CAST(inr.MIS_Charge_INR - inr.Expected_Charge_INR AS DECIMAL(16,2)) AS Rate_Variance_INR,
    CASE
        WHEN Rate_ID IS NULL THEN 'Unmatched - no agreement rate'
        WHEN ABS(inr.MIS_Charge_INR - inr.Expected_Charge_INR) < 1
             THEN 'Match'
        WHEN inr.MIS_Charge_INR - inr.Expected_Charge_INR < 0
             THEN 'Undercharged (Leakage)'
        ELSE 'Overcharged'
    END AS Variance_Status,
    CASE WHEN Rate_ID IS NOT NULL
          AND ABS(inr.MIS_Charge_INR - inr.Expected_Charge_INR) >= 1
         THEN 1 ELSE 0 END AS Is_Mismatch
FROM calc
CROSS APPLY (SELECT
    CAST(Total_Charge * ISNULL(FX_Rate,1) AS DECIMAL(16,2))            AS MIS_Charge_INR,
    CAST(Expected_Charge_RateCur * ISNULL(FX_Rate,1) AS DECIMAL(16,2)) AS Expected_Charge_INR
) inr;
GO

PRINT 'Core view created: dwh.vw_Fact_Rate_Variance';
GO
