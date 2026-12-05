/*===========================================================================
  PROJECT : Airline Rate Verification & Revenue Leakage Analysis
  FILE    : 01_Create_Database.sql
  PURPOSE : Create the project database and schemas.
  RUN     : Once, first. Then run 02 -> 06 in order.
===========================================================================*/

IF DB_ID('AirlineRateVerification') IS NULL
    CREATE DATABASE AirlineRateVerification;
GO

USE AirlineRateVerification;
GO

-- Schemas: stg = raw staging (as loaded), dwh = cleaned model consumed by Power BI
IF SCHEMA_ID('stg') IS NULL EXEC('CREATE SCHEMA stg');
IF SCHEMA_ID('dwh') IS NULL EXEC('CREATE SCHEMA dwh');
GO

PRINT 'Database AirlineRateVerification ready. Schemas: stg, dwh';
GO
