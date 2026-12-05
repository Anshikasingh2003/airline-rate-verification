/*===========================================================================
  FILE    : 03_Load_Data.sql
  PURPOSE : Load the CSV_for_SQL files into the stg.* tables.
  METHOD  : BULK INSERT with FORMAT='CSV' (SQL Server 2017+).

  BEFORE RUNNING:
    1. Set @DataPath below to the folder that contains the CSV files, e.g.
       C:\Users\admin\Desktop\Airline_Rate_Verification_Project\01_Raw_Data\CSV_for_SQL\
       (keep the trailing backslash).
    2. The SQL Server *service account* must be able to read that folder.
       Desktop sometimes blocks the service account - if BULK INSERT returns
       "Cannot bulk load / Access is denied", copy the CSV_for_SQL folder to
       C:\Data\ and point @DataPath there, OR use the GUI alternative below.

  GUI ALTERNATIVE (no permissions needed):
    Right-click the database > Tasks > Import Flat File... and import each CSV
    into the matching stg table. Do this once per file. Same result.

  NOTE: the CSV files use LF line endings. Do not open & re-save them in Excel
        before loading (that switches them to CRLF). Load the originals.
===========================================================================*/
USE AirlineRateVerification;
GO
SET NOCOUNT ON;

DECLARE @DataPath NVARCHAR(400) =
        N'C:\Users\admin\Desktop\Airline_Rate_Verification_Project\01_Raw_Data\CSV_for_SQL\';

DECLARE @sql NVARCHAR(MAX);

-- generic loader: truncate then bulk insert
DECLARE @tables TABLE(tbl SYSNAME, file_name NVARCHAR(120));
INSERT INTO @tables VALUES
 ('stg.Airline_Master'           ,'Airline_Master.csv'),
 ('stg.Airline_Agreement_Header' ,'Airline_Agreement_Header.csv'),
 ('stg.Airline_Agreement_Rates'  ,'Airline_Agreement_Rates.csv'),
 ('stg.Service_Master'           ,'Service_Master.csv'),
 ('stg.Airline_Handling_Charges' ,'Airline_Handling_Charges.csv'),
 ('stg.Currency_Exchange_Rates'  ,'Currency_Exchange_Rates.csv'),
 ('stg.Airport_Master'           ,'Airport_Master.csv'),
 ('stg.Airline_Code_Mapping'     ,'Airline_Code_Mapping.csv'),
 ('stg.MIS_Transactions_Import'  ,'MIS_Transactions_Import.csv'),
 ('stg.MIS_Transactions_Export'  ,'MIS_Transactions_Export.csv');

DECLARE @tbl SYSNAME, @file NVARCHAR(120);
DECLARE c CURSOR FOR SELECT tbl, file_name FROM @tables;
OPEN c; FETCH NEXT FROM c INTO @tbl, @file;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'TRUNCATE TABLE ' + @tbl + N';
                 BULK INSERT ' + @tbl + N'
                 FROM ''' + @DataPath + @file + N'''
                 WITH (FORMAT=''CSV'', FIRSTROW=2, FIELDQUOTE=''"'',
                       FIELDTERMINATOR='','', ROWTERMINATOR=''0x0a'', TABLOCK);';
    BEGIN TRY
        EXEC sp_executesql @sql;
        PRINT 'Loaded ' + @tbl;
    END TRY
    BEGIN CATCH
        PRINT 'FAILED ' + @tbl + ' -> ' + ERROR_MESSAGE();
    END CATCH
    FETCH NEXT FROM c INTO @tbl, @file;
END
CLOSE c; DEALLOCATE c;
GO

-- quick row-count check
SELECT 'Airline_Master' t, COUNT(*) n FROM stg.Airline_Master
UNION ALL SELECT 'Agreement_Header', COUNT(*) FROM stg.Airline_Agreement_Header
UNION ALL SELECT 'Agreement_Rates', COUNT(*) FROM stg.Airline_Agreement_Rates
UNION ALL SELECT 'Service_Master', COUNT(*) FROM stg.Service_Master
UNION ALL SELECT 'Handling_Charges', COUNT(*) FROM stg.Airline_Handling_Charges
UNION ALL SELECT 'Exchange_Rates', COUNT(*) FROM stg.Currency_Exchange_Rates
UNION ALL SELECT 'Airport_Master', COUNT(*) FROM stg.Airport_Master
UNION ALL SELECT 'Code_Mapping', COUNT(*) FROM stg.Airline_Code_Mapping
UNION ALL SELECT 'MIS_Import', COUNT(*) FROM stg.MIS_Transactions_Import
UNION ALL SELECT 'MIS_Export', COUNT(*) FROM stg.MIS_Transactions_Export;
GO
/* Expected: Import 8300, Export 7100, Rates 3261, Airlines 45, Mapping 231,
   Exchange 905, Airports 51, Services 12, Handling 135, Agreements 55 */
