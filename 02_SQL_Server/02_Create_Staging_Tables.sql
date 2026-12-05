/*===========================================================================
  FILE    : 02_Create_Staging_Tables.sql
  PURPOSE : Raw staging tables (schema = stg). Columns mirror the CSV files.
            Transaction date columns are kept as VARCHAR on purpose - the raw
            MIS data stores dates in several text formats and is cleaned later.
===========================================================================*/
USE AirlineRateVerification;
GO

IF OBJECT_ID('stg.Airline_Master')            IS NOT NULL DROP TABLE stg.Airline_Master;
IF OBJECT_ID('stg.Airline_Agreement_Header')  IS NOT NULL DROP TABLE stg.Airline_Agreement_Header;
IF OBJECT_ID('stg.Airline_Agreement_Rates')   IS NOT NULL DROP TABLE stg.Airline_Agreement_Rates;
IF OBJECT_ID('stg.Service_Master')            IS NOT NULL DROP TABLE stg.Service_Master;
IF OBJECT_ID('stg.Airline_Handling_Charges')  IS NOT NULL DROP TABLE stg.Airline_Handling_Charges;
IF OBJECT_ID('stg.Currency_Exchange_Rates')   IS NOT NULL DROP TABLE stg.Currency_Exchange_Rates;
IF OBJECT_ID('stg.Airport_Master')            IS NOT NULL DROP TABLE stg.Airport_Master;
IF OBJECT_ID('stg.Airline_Code_Mapping')      IS NOT NULL DROP TABLE stg.Airline_Code_Mapping;
IF OBJECT_ID('stg.MIS_Transactions_Import')   IS NOT NULL DROP TABLE stg.MIS_Transactions_Import;
IF OBJECT_ID('stg.MIS_Transactions_Export')   IS NOT NULL DROP TABLE stg.MIS_Transactions_Export;
GO

CREATE TABLE stg.Airline_Master(
    Airline_ID      VARCHAR(10),
    Airline_Name    VARCHAR(100),
    Airline_Code    VARCHAR(5),
    Airline_Alias   VARCHAR(100),
    Country         VARCHAR(50),
    Currency        VARCHAR(5),
    Contract_Status VARCHAR(15),
    Effective_From  DATE,
    Effective_To    DATE
);

CREATE TABLE stg.Airline_Agreement_Header(
    Agreement_ID     VARCHAR(10),
    Airline_ID       VARCHAR(10),
    Agreement_No     VARCHAR(40),
    Agreement_Type   VARCHAR(15),
    Agreement_Date   DATE,
    Effective_From   DATE,
    Effective_To     DATE,
    Agreement_Status VARCHAR(15),
    Approved_By      VARCHAR(50),
    Currency         VARCHAR(5)
);

CREATE TABLE stg.Airline_Agreement_Rates(
    Rate_ID             VARCHAR(10),
    Agreement_ID        VARCHAR(10),
    Airline_ID          VARCHAR(10),
    Service_Code        VARCHAR(10),
    Service_Description VARCHAR(100),
    Shipment_Type       VARCHAR(10),
    Cargo_Type          VARCHAR(15),
    Weight_From         DECIMAL(12,2),
    Weight_To           DECIMAL(12,2),
    Rate_Basis          VARCHAR(10),
    Agreed_Rate         DECIMAL(14,4),
    Minimum_Charge      DECIMAL(14,2),
    Maximum_Charge      DECIMAL(14,2),
    Currency            VARCHAR(5),
    Rate_Effective_From DATE,
    Rate_Effective_To   DATE
);

CREATE TABLE stg.Service_Master(
    Service_Code     VARCHAR(10),
    Service_Name     VARCHAR(60),
    Service_Category VARCHAR(30),
    Shipment_Type    VARCHAR(10),
    Charge_Basis     VARCHAR(10),
    Tax_Applicable   VARCHAR(5),
    Service_Status   VARCHAR(10)
);

CREATE TABLE stg.Airline_Handling_Charges(
    Charge_ID       VARCHAR(10),
    Airline_ID      VARCHAR(10),
    Service_Code    VARCHAR(10),
    Handling_Charge DECIMAL(14,4),
    Charge_Basis    VARCHAR(10),
    Minimum_Charge  DECIMAL(14,2),
    Maximum_Charge  DECIMAL(14,2),
    Effective_From  DATE,
    Effective_To    DATE
);

CREATE TABLE stg.Currency_Exchange_Rates(
    Exchange_ID   VARCHAR(10),
    Currency_Code VARCHAR(5),
    Exchange_Date DATE,
    Exchange_Rate DECIMAL(14,4),
    Base_Currency VARCHAR(5),
    Source        VARCHAR(40)
);

CREATE TABLE stg.Airport_Master(
    Airport_Code VARCHAR(5),
    Airport_Name VARCHAR(80),
    City         VARCHAR(50),
    Country      VARCHAR(50),
    Region       VARCHAR(30)
);

CREATE TABLE stg.Airline_Code_Mapping(
    Lookup_Value VARCHAR(100),
    Mapping_Type VARCHAR(15),
    Airline_Code VARCHAR(5),
    Airline_ID   VARCHAR(10),
    Airline_Name VARCHAR(100)
);

-- Transaction tables: dates as VARCHAR (raw, multi-format); charges as DECIMAL
CREATE TABLE stg.MIS_Transactions_Import(
    Transaction_ID    VARCHAR(15),
    AWB_No            VARCHAR(30),
    Airline_Code      VARCHAR(5),
    Airline_Name_Raw  VARCHAR(100),
    Flight_No         VARCHAR(10),
    Flight_Date       VARCHAR(20),
    Received_Date     VARCHAR(20),
    Customer_Name     VARCHAR(60),
    Agent_Name        VARCHAR(60),
    Origin            VARCHAR(5),
    Destination       VARCHAR(5),
    Gross_Weight      DECIMAL(12,2),
    Chargeable_Weight DECIMAL(12,2),
    Pieces            INT,
    Cargo_Type        VARCHAR(15),
    Service_Code      VARCHAR(10),
    Rate_Charged      DECIMAL(14,4),
    Total_Charge      DECIMAL(14,2),
    Currency          VARCHAR(5)
);

CREATE TABLE stg.MIS_Transactions_Export(
    Transaction_ID    VARCHAR(15),
    Export_Ref_No     VARCHAR(30),
    AWB_No            VARCHAR(30),
    Airline_Code      VARCHAR(5),
    Airline_Name_Raw  VARCHAR(100),
    Booking_Date      VARCHAR(20),
    Departure_Date    VARCHAR(20),
    Shipper_Name      VARCHAR(60),
    Consignee_Name    VARCHAR(60),
    Origin            VARCHAR(5),
    Destination       VARCHAR(5),
    Gross_Weight      DECIMAL(12,2),
    Chargeable_Weight DECIMAL(12,2),
    Shipment_Type     VARCHAR(10),
    Cargo_Type        VARCHAR(15),
    Service_Code      VARCHAR(10),
    Rate_Charged      DECIMAL(14,4),
    Total_Charge      DECIMAL(14,2),
    Currency          VARCHAR(5)
);
GO
PRINT 'Staging tables created in schema stg.';
GO
