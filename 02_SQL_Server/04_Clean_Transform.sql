/*===========================================================================
  FILE    : 04_Clean_Transform.sql
  PURPOSE : Clean + standardise the raw MIS data and build the cleaned,
            appended transaction view consumed by the rate-matching step.
  COVERS  : Power Query steps 3-8 (append import/export, standardise airline,
            clean AWB, multi-format date conversion, resolve missing codes,
            duplicate detection), in SQL.
===========================================================================*/
USE AirlineRateVerification;
GO

/*--- Helper: parse a date stored in any of the 4 raw text formats ---------*/
IF OBJECT_ID('dbo.fn_ParseDate') IS NOT NULL DROP FUNCTION dbo.fn_ParseDate;
GO
CREATE FUNCTION dbo.fn_ParseDate(@s VARCHAR(20))
RETURNS DATE
AS
BEGIN
    IF @s IS NULL OR LTRIM(RTRIM(@s)) = '' RETURN NULL;
    RETURN COALESCE(
        TRY_CONVERT(DATE, @s, 23),                      -- yyyy-mm-dd
        TRY_CONVERT(DATE, @s, 103),                     -- dd/mm/yyyy
        TRY_CONVERT(DATE, REPLACE(@s,'-',' '), 106),    -- dd-Mon-yyyy
        TRY_CONVERT(DATE, @s, 104)                      -- dd.mm.yyyy
    );
END;
GO

/*--- Helper: clean an AWB (strip spaces, tabs, unify separators) ----------*/
IF OBJECT_ID('dbo.fn_CleanAWB') IS NOT NULL DROP FUNCTION dbo.fn_CleanAWB;
GO
CREATE FUNCTION dbo.fn_CleanAWB(@s VARCHAR(30))
RETURNS VARCHAR(30)
AS
BEGIN
    RETURN REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@s,''))),' ',''),'/','-'),CHAR(9),'');
END;
GO

/*--- Unified, cleaned transaction view ------------------------------------
     Import + Export appended, airline code resolved via mapping table,
     dates parsed, AWB cleaned. Shipment_Type derived per source.          */
IF OBJECT_ID('dwh.vw_Transactions_Clean') IS NOT NULL DROP VIEW dwh.vw_Transactions_Clean;
GO
CREATE VIEW dwh.vw_Transactions_Clean
AS
WITH src AS (
    SELECT  Transaction_ID, AWB_No, Airline_Code, Airline_Name_Raw,
            Flight_Date AS Txn_Date_Raw, 'Import' AS Shipment_Type,
            Origin, Destination, Gross_Weight, Chargeable_Weight,
            Cargo_Type, Service_Code, Rate_Charged, Total_Charge, Currency,
            Customer_Name AS Party_Name
    FROM    stg.MIS_Transactions_Import
    UNION ALL
    SELECT  Transaction_ID, AWB_No, Airline_Code, Airline_Name_Raw,
            Departure_Date AS Txn_Date_Raw, 'Export' AS Shipment_Type,
            Origin, Destination, Gross_Weight, Chargeable_Weight,
            Cargo_Type, Service_Code, Rate_Charged, Total_Charge, Currency,
            Shipper_Name AS Party_Name
    FROM    stg.MIS_Transactions_Export
),
resolved AS (
    SELECT  s.*,
            dbo.fn_CleanAWB(s.AWB_No)              AS AWB_Clean,
            dbo.fn_ParseDate(s.Txn_Date_Raw)       AS Txn_Date,
            LEFT(REPLACE(dbo.fn_CleanAWB(s.AWB_No),'-',''),3) AS AWB_Prefix
    FROM src s
)
, mapu AS (
    -- one row per lookup value (case-insensitive), regardless of mapping type:
    -- a value like 'EK' can be both a code and an alias, and SQL Server's
    -- case-insensitive collation would otherwise match duplicate rows.
    SELECT UPPER(Lookup_Value) AS Lookup_U,
           MAX(Airline_ID)     AS Airline_ID,
           MAX(Airline_Code)   AS Airline_Code
    FROM stg.Airline_Code_Mapping
    GROUP BY UPPER(Lookup_Value)
)
SELECT
    r.Transaction_ID,
    r.AWB_Clean,
    r.AWB_Prefix,
    -- resolve airline, in priority order: code -> alias name -> AWB prefix
    COALESCE(mc.Airline_ID, ma.Airline_ID, mp.Airline_ID) AS Airline_ID,
    COALESCE(mc.Airline_Code, ma.Airline_Code, mp.Airline_Code) AS Airline_Code,
    r.Txn_Date,
    r.Shipment_Type,
    r.Cargo_Type,
    r.Origin, r.Destination,
    r.Gross_Weight, r.Chargeable_Weight,
    r.Service_Code,
    r.Rate_Charged,
    r.Total_Charge,
    r.Currency,
    r.Party_Name
FROM resolved r
LEFT JOIN mapu mc ON mc.Lookup_U = UPPER(ISNULL(r.Airline_Code,''))
LEFT JOIN mapu ma ON ma.Lookup_U = UPPER(ISNULL(r.Airline_Name_Raw,''))
LEFT JOIN mapu mp ON mp.Lookup_U = r.AWB_Prefix;
GO

/*--- Error / rejected-record view (Power Query step 14) -------------------*/
IF OBJECT_ID('dwh.vw_Error_Records') IS NOT NULL DROP VIEW dwh.vw_Error_Records;
GO
CREATE VIEW dwh.vw_Error_Records
AS
SELECT  c.Transaction_ID, c.AWB_Clean, c.Airline_ID, c.Service_Code,
        c.Chargeable_Weight, c.Txn_Date, c.Total_Charge, c.Currency,
        CASE
            WHEN c.AWB_Clean = ''                         THEN 'Missing AWB'
            WHEN c.Airline_ID IS NULL                     THEN 'Unknown airline / unmapped code'
            WHEN sm.Service_Code IS NULL                  THEN 'Invalid service code'
            WHEN c.Chargeable_Weight IS NULL
                 OR c.Chargeable_Weight <= 0             THEN 'Invalid weight'
            WHEN c.Txn_Date IS NULL                       THEN 'Invalid / missing date'
            WHEN c.Total_Charge < 0                       THEN 'Negative charge'
        END AS Error_Reason
FROM dwh.vw_Transactions_Clean c
LEFT JOIN stg.Service_Master sm ON sm.Service_Code = c.Service_Code
WHERE c.AWB_Clean = ''
   OR c.Airline_ID IS NULL
   OR sm.Service_Code IS NULL
   OR c.Chargeable_Weight IS NULL OR c.Chargeable_Weight <= 0
   OR c.Txn_Date IS NULL
   OR c.Total_Charge < 0;
GO

/*--- Valid transactions = clean minus errors ------------------------------*/
IF OBJECT_ID('dwh.vw_Transactions_Valid') IS NOT NULL DROP VIEW dwh.vw_Transactions_Valid;
GO
CREATE VIEW dwh.vw_Transactions_Valid
AS
SELECT c.*
FROM dwh.vw_Transactions_Clean c
WHERE NOT EXISTS (SELECT 1 FROM dwh.vw_Error_Records e
                  WHERE e.Transaction_ID = c.Transaction_ID
                    AND e.AWB_Clean = c.AWB_Clean);
GO

/*--- Duplicate flags (step 8) ---------------------------------------------*/
IF OBJECT_ID('dwh.vw_Duplicate_Checks') IS NOT NULL DROP VIEW dwh.vw_Duplicate_Checks;
GO
CREATE VIEW dwh.vw_Duplicate_Checks
AS
SELECT Transaction_ID, COUNT(*) AS Occurrences, 'Duplicate Transaction_ID' AS Issue
FROM dwh.vw_Transactions_Valid
GROUP BY Transaction_ID HAVING COUNT(*) > 1
UNION ALL
SELECT AWB_Clean, COUNT(*), 'Duplicate AWB'
FROM dwh.vw_Transactions_Valid
WHERE AWB_Clean <> ''
GROUP BY AWB_Clean HAVING COUNT(*) > 1;
GO

PRINT 'Cleaning views created: vw_Transactions_Clean, vw_Transactions_Valid, vw_Error_Records, vw_Duplicate_Checks';
GO
