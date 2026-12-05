/*===========================================================================
  FILE    : 06_Model_And_Validation.sql
  PURPOSE : Expose the star-schema objects Power BI will import (facts + dims),
            build a Date dimension, and run a validation summary that should
            match the expected figures listed at the end of this script.
===========================================================================*/
USE AirlineRateVerification;
GO

/*--------------------------- DIMENSIONS -----------------------------------*/
IF OBJECT_ID('dwh.Dim_Airline') IS NOT NULL DROP VIEW dwh.Dim_Airline;
GO
CREATE VIEW dwh.Dim_Airline AS
SELECT am.Airline_ID, am.Airline_Name, am.Airline_Code, am.Country,
       am.Currency, am.Contract_Status, am.Effective_From, am.Effective_To
FROM stg.Airline_Master am;
GO

IF OBJECT_ID('dwh.Dim_Service') IS NOT NULL DROP VIEW dwh.Dim_Service;
GO
CREATE VIEW dwh.Dim_Service AS
SELECT Service_Code, Service_Name, Service_Category, Shipment_Type AS Service_Shipment,
       Charge_Basis, Tax_Applicable, Service_Status
FROM stg.Service_Master;
GO

IF OBJECT_ID('dwh.Dim_Airport') IS NOT NULL DROP VIEW dwh.Dim_Airport;
GO
CREATE VIEW dwh.Dim_Airport AS
SELECT Airport_Code, Airport_Name, City, Country, Region FROM stg.Airport_Master;
GO

IF OBJECT_ID('dwh.Dim_Currency') IS NOT NULL DROP VIEW dwh.Dim_Currency;
GO
CREATE VIEW dwh.Dim_Currency AS
SELECT DISTINCT Currency_Code, Base_Currency FROM stg.Currency_Exchange_Rates
UNION SELECT 'INR','INR';
GO

IF OBJECT_ID('dwh.Dim_Shipment_Type') IS NOT NULL DROP VIEW dwh.Dim_Shipment_Type;
GO
CREATE VIEW dwh.Dim_Shipment_Type AS
SELECT 'Import' AS Shipment_Type UNION ALL SELECT 'Export';
GO

/*--------------------------- DATE DIMENSION -------------------------------*/
IF OBJECT_ID('dwh.Dim_Date') IS NOT NULL DROP TABLE dwh.Dim_Date;
GO
CREATE TABLE dwh.Dim_Date(
    [Date] DATE PRIMARY KEY, [Year] INT, [Quarter] CHAR(2), [Month_No] INT,
    [Month_Name] VARCHAR(10), [Month_Year] VARCHAR(10), [Day] INT,
    [Day_Name] VARCHAR(10), [Week_No] INT, [Is_Weekend] BIT);
GO
;WITH d AS (
    SELECT CAST('2025-01-01' AS DATE) AS dt
    UNION ALL SELECT DATEADD(DAY,1,dt) FROM d WHERE dt < '2026-12-31')
INSERT INTO dwh.Dim_Date
SELECT dt, YEAR(dt), 'Q'+CAST(DATEPART(QUARTER,dt) AS CHAR(1)),
       MONTH(dt), LEFT(DATENAME(MONTH,dt),3),
       LEFT(DATENAME(MONTH,dt),3)+'-'+RIGHT(CAST(YEAR(dt) AS CHAR(4)),2),
       DAY(dt), LEFT(DATENAME(WEEKDAY,dt),3), DATEPART(WEEK,dt),
       CASE WHEN DATEPART(WEEKDAY,dt) IN (1,7) THEN 1 ELSE 0 END
FROM d OPTION (MAXRECURSION 1000);
GO

/*--------------------------- FACTS ----------------------------------------*/
-- Fact 1: transaction-level rate variance (main fact) - already a view
--         dwh.vw_Fact_Rate_Variance  (from 05)

-- Fact 2: agreement rate catalogue (for rate-card analysis)
IF OBJECT_ID('dwh.Fact_Agreement_Rates') IS NOT NULL DROP VIEW dwh.Fact_Agreement_Rates;
GO
CREATE VIEW dwh.Fact_Agreement_Rates AS
SELECT Rate_ID, Agreement_ID, Airline_ID, Service_Code, Shipment_Type, Cargo_Type,
       Weight_From, Weight_To, Rate_Basis, Agreed_Rate, Minimum_Charge,
       Maximum_Charge, Currency, Rate_Effective_From, Rate_Effective_To
FROM stg.Airline_Agreement_Rates;
GO

/*--------------------------- VALIDATION -----------------------------------*/
PRINT '=============== RECONCILIATION SUMMARY ===============';

SELECT
  (SELECT COUNT(*) FROM dwh.vw_Transactions_Clean)        AS Total_Transactions,
  (SELECT COUNT(*) FROM dwh.vw_Transactions_Valid)        AS Valid_Transactions,
  (SELECT COUNT(*) FROM dwh.vw_Error_Records)             AS Rejected_Records,
  (SELECT COUNT(*) FROM dwh.vw_Duplicate_Checks
     WHERE Issue='Duplicate Transaction_ID')              AS Dup_TxnIDs,
  (SELECT COUNT(*) FROM dwh.vw_Duplicate_Checks
     WHERE Issue='Duplicate AWB')                         AS Dup_AWBs;

SELECT
  CAST(SUM(MIS_Charge_INR)      AS DECIMAL(18,2)) AS Total_MIS_Charges_INR,
  CAST(SUM(Expected_Charge_INR) AS DECIMAL(18,2)) AS Expected_Charges_INR,
  CAST(SUM(Rate_Variance_INR)   AS DECIMAL(18,2)) AS Net_Variance_INR,
  SUM(Is_Mismatch)                               AS Mismatch_Count,
  CAST(100.0*SUM(CASE WHEN Variance_Status='Match' THEN 1 ELSE 0 END)
       /COUNT(*) AS DECIMAL(5,2))                 AS Rate_Accuracy_Pct,
  CAST(-SUM(CASE WHEN Variance_Status='Undercharged (Leakage)'
            THEN Rate_Variance_INR ELSE 0 END) AS DECIMAL(18,2)) AS Potential_Leakage_INR,
  CAST(SUM(CASE WHEN Variance_Status='Overcharged'
            THEN Rate_Variance_INR ELSE 0 END) AS DECIMAL(18,2)) AS Overcharged_INR
FROM dwh.vw_Fact_Rate_Variance;

-- Top airlines by leakage
SELECT TOP 10 a.Airline_Name,
       COUNT(*) AS Txns,
       CAST(-SUM(CASE WHEN f.Variance_Status='Undercharged (Leakage)'
            THEN f.Rate_Variance_INR ELSE 0 END) AS DECIMAL(18,2)) AS Leakage_INR,
       CAST(100.0*SUM(CASE WHEN f.Variance_Status='Match' THEN 1 ELSE 0 END)
            /COUNT(*) AS DECIMAL(5,2)) AS Accuracy_Pct
FROM dwh.vw_Fact_Rate_Variance f
JOIN dwh.Dim_Airline a ON a.Airline_ID = f.Airline_ID
GROUP BY a.Airline_Name
ORDER BY Leakage_INR DESC;
GO
/* Expected results (independently reproduced in Python and in the
   Power BI model; all three agree to the paisa):
   Total 15400, Valid 15345, Rejected 55, Dup TxnIDs 15, Dup AWBs 45,
   MIS 1,47,24,663.48 | Expected 1,46,45,672.68 | Net variance 78,990.80,
   Mismatch 766, Accuracy 95.01%, Leakage 1,19,191.07, Overcharged 1,98,310.76.
   All rounding is half-away-from-zero (SQL DECIMAL semantics); the Python
   reference uses the same rule, so the figures reconcile exactly. */
