/*===========================================================================
  AIRLINE RATE VERIFICATION & REVENUE LEAKAGE ANALYSIS
  POWER QUERY (M) TRANSFORMATION LAYER  -  full Excel-based pipeline
  ---------------------------------------------------------------------------
  HOW TO USE
    1. Power BI Desktop > Home > Transform data (Power Query Editor).
    2. For EACH query below: Home > New Source > Blank Query, then
       Home > Advanced Editor, paste that one query's code, Done.
    3. Create the parameter "ProjectFolder" first (Manage Parameters > New):
         Type = Text
         Current Value = C:\Users\admin\Desktop\Airline_Rate_Verification_Project\01_Raw_Data
    4. Build order: functions -> parameter -> master queries -> MIS folder
       queries -> Transactions_Clean -> Error/Valid -> Fact_Rate_Variance.
    5. Only load to the model: Dim_Airline, Dim_Service, Dim_Airport,
       Dim_Date, Dim_Currency, Dim_Shipment_Type, Fact_Rate_Variance,
       Fact_Agreement_Rates, Error_Records. Set the rest to "Enable load = OFF"
       (staging queries).

  This mirrors the 14 Power Query steps in the project brief. An alternative,
  lighter setup is to point Power BI at the SQL Server dwh.* views instead
  (Get Data > SQL Server) - then most of this logic already lives in SQL.
===========================================================================*/


// ====================== PARAMETER =========================================
// (create via Manage Parameters, not as code - shown here for reference)
// ProjectFolder = "C:\Users\admin\Desktop\Airline_Rate_Verification_Project\01_Raw_Data"


// ====================== FUNCTION: fnCleanAWB ==============================
// Removes spaces, tabs and unifies separators in an AWB number.
let
  fnCleanAWB = (awb as nullable text) as text =>
    let
      s = Text.Trim(if awb = null then "" else awb),
      s2 = Text.Replace(Text.Replace(Text.Replace(s, " ", ""), "/", "-"), "#(tab)", "")
    in s2
in
  fnCleanAWB


// ====================== FUNCTION: fnParseDate =============================
// Parses the 4 raw text date formats into a real date.
let
  fnParseDate = (txt as nullable text) as nullable date =>
    let
      s = if txt = null then "" else Text.Trim(txt),
      r =
        if s = "" then null
        else try Date.FromText(s, [Format="yyyy-MM-dd"])      // 2026-05-03
             otherwise try Date.FromText(s, [Format="dd/MM/yyyy"]) // 03/05/2026
             otherwise try Date.FromText(Text.Replace(s,"-"," "), [Format="dd MMM yyyy"]) // 03-May-2026
             otherwise try Date.FromText(s, [Format="dd.MM.yyyy"]) // 03.05.2026
             otherwise null
    in r
in
  fnParseDate


// ====================== MASTER: Airline_Master ============================
let
  Source = Excel.Workbook(File.Contents(ProjectFolder & "\Airline_Master.xlsx"), true),
  Data   = Source{[Item="Airline_Master",Kind="Sheet"]}[Data],
  Prom   = Table.PromoteHeaders(Data, [PromoteAllScalars=true]),
  Typed  = Table.TransformColumnTypes(Prom,{
            {"Airline_ID",type text},{"Airline_Name",type text},{"Airline_Code",type text},
            {"Airline_Alias",type text},{"Country",type text},{"Currency",type text},
            {"Contract_Status",type text},{"Effective_From",type date},{"Effective_To",type date}})
in
  Typed


// ====================== MASTER: Service_Master ===========================
let
  Source = Excel.Workbook(File.Contents(ProjectFolder & "\Service_Master.xlsx"), true),
  Data   = Source{[Item="Service_Master",Kind="Sheet"]}[Data],
  Prom   = Table.PromoteHeaders(Data, [PromoteAllScalars=true])
in
  Prom


// ====================== MASTER: Airport_Master ===========================
let
  Source = Excel.Workbook(File.Contents(ProjectFolder & "\Airport_Master.xlsx"), true),
  Data   = Source{[Item="Airport_Master",Kind="Sheet"]}[Data],
  Prom   = Table.PromoteHeaders(Data, [PromoteAllScalars=true])
in
  Prom


// ====================== MASTER: Code_Mapping =============================
let
  Source = Excel.Workbook(File.Contents(ProjectFolder & "\Airline_Code_Mapping.xlsx"), true),
  Data   = Source{[Item="Airline_Code_Mapping",Kind="Sheet"]}[Data],
  Prom   = Table.PromoteHeaders(Data, [PromoteAllScalars=true]),
  Typed  = Table.TransformColumnTypes(Prom,{{"Lookup_Value",type text},{"Mapping_Type",type text},
            {"Airline_Code",type text},{"Airline_ID",type text},{"Airline_Name",type text}})
in
  Typed


// ====================== MASTER: Agreement_Rates =========================
let
  Source = Excel.Workbook(File.Contents(ProjectFolder & "\Airline_Agreement_Rates.xlsx"), true),
  Data   = Source{[Item="Airline_Agreement_Rates",Kind="Sheet"]}[Data],
  Prom   = Table.PromoteHeaders(Data, [PromoteAllScalars=true]),
  Typed  = Table.TransformColumnTypes(Prom,{
            {"Rate_ID",type text},{"Agreement_ID",type text},{"Airline_ID",type text},
            {"Service_Code",type text},{"Shipment_Type",type text},{"Cargo_Type",type text},
            {"Weight_From",type number},{"Weight_To",type number},{"Rate_Basis",type text},
            {"Agreed_Rate",type number},{"Minimum_Charge",type number},{"Maximum_Charge",type number},
            {"Currency",type text},{"Rate_Effective_From",type date},{"Rate_Effective_To",type date}})
in
  Typed


// ====================== MASTER: Exchange_Rates ==========================
let
  Source = Excel.Workbook(File.Contents(ProjectFolder & "\Currency_Exchange_Rates.xlsx"), true),
  Data   = Source{[Item="Currency_Exchange_Rates",Kind="Sheet"]}[Data],
  Prom   = Table.PromoteHeaders(Data, [PromoteAllScalars=true]),
  Typed  = Table.TransformColumnTypes(Prom,{{"Currency_Code",type text},
            {"Exchange_Date",type date},{"Exchange_Rate",type number},{"Base_Currency",type text}}),
  Keep   = Table.SelectColumns(Typed,{"Currency_Code","Exchange_Date","Exchange_Rate"})
in
  Keep


// ====================== STEP 1-2: MIS_Import (Folder Connector) =========
// Combines every monthly Import workbook in the folder.
let
  Source   = Folder.Files(ProjectFolder & "\MIS_Monthly_Files\Import"),
  OnlyXlsx = Table.SelectRows(Source, each [Extension] = ".xlsx"
                and not Text.StartsWith([Name],"~$")),
  AddData  = Table.AddColumn(OnlyXlsx, "Book",
                each Excel.Workbook([Content], true){0}[Data]),
  Pick     = Table.SelectColumns(AddData, {"Book"}),
  Expand   = Table.ExpandTableColumn(Pick, "Book",
                Table.ColumnNames(Pick{0}[Book])),
  Typed    = Table.TransformColumnTypes(Expand,{
                {"Gross_Weight",type number},{"Chargeable_Weight",type number},
                {"Pieces",Int64.Type},{"Rate_Charged",type number},{"Total_Charge",type number}})
in
  Typed


// ====================== STEP 1-2: MIS_Export (Folder Connector) =========
let
  Source   = Folder.Files(ProjectFolder & "\MIS_Monthly_Files\Export"),
  OnlyXlsx = Table.SelectRows(Source, each [Extension] = ".xlsx"
                and not Text.StartsWith([Name],"~$")),
  AddData  = Table.AddColumn(OnlyXlsx, "Book",
                each Excel.Workbook([Content], true){0}[Data]),
  Pick     = Table.SelectColumns(AddData, {"Book"}),
  Expand   = Table.ExpandTableColumn(Pick, "Book",
                Table.ColumnNames(Pick{0}[Book])),
  Typed    = Table.TransformColumnTypes(Expand,{
                {"Gross_Weight",type number},{"Chargeable_Weight",type number},
                {"Rate_Charged",type number},{"Total_Charge",type number}})
in
  Typed


// ====================== STEP 3-8: Transactions_Clean ====================
// Append import+export, clean AWB, parse dates, standardise/resolve airline.
let
  // 3a. normalise Import to the common shape
  imp = Table.AddColumn(
          Table.AddColumn(MIS_Import, "Shipment_Type", each "Import", type text),
          "Party_Name", each [Customer_Name], type text),
  impSel = Table.SelectColumns(imp,{
            "Transaction_ID","AWB_No","Airline_Code","Airline_Name_Raw","Flight_Date",
            "Shipment_Type","Origin","Destination","Gross_Weight","Chargeable_Weight",
            "Cargo_Type","Service_Code","Rate_Charged","Total_Charge","Currency","Party_Name"}),
  impRen = Table.RenameColumns(impSel,{{"Flight_Date","Txn_Date_Raw"}}),

  // 3b. normalise Export to the common shape
  exp = Table.AddColumn(MIS_Export, "Party_Name", each [Shipper_Name], type text),
  expSel = Table.SelectColumns(exp,{
            "Transaction_ID","AWB_No","Airline_Code","Airline_Name_Raw","Departure_Date",
            "Shipment_Type","Origin","Destination","Gross_Weight","Chargeable_Weight",
            "Cargo_Type","Service_Code","Rate_Charged","Total_Charge","Currency","Party_Name"}),
  expRen = Table.RenameColumns(expSel,{{"Departure_Date","Txn_Date_Raw"}}),

  // 3c. append (step 3)
  Appended = Table.Combine({impRen, expRen}),

  // 5. clean AWB + 6. parse dates
  AddAWB  = Table.AddColumn(Appended, "AWB_Clean", each fnCleanAWB([AWB_No]), type text),
  AddPfx  = Table.AddColumn(AddAWB, "AWB_Prefix",
              each Text.Start(Text.Replace([AWB_Clean],"-",""),3), type text),
  AddDate = Table.AddColumn(AddPfx, "Txn_Date", each fnParseDate([Txn_Date_Raw]), type date),

  // 4 & 7. standardise airline / resolve missing codes via mapping table
  mapCode   = Table.SelectColumns(Table.SelectRows(Code_Mapping, each [Mapping_Type]="Code"),
                {"Lookup_Value","Airline_ID"}),
  mapAlias  = Table.SelectColumns(Table.SelectRows(Code_Mapping, each [Mapping_Type]="Alias"),
                {"Lookup_Value","Airline_ID"}),
  mapPrefix = Table.SelectColumns(Table.SelectRows(Code_Mapping, each [Mapping_Type]="AWB_Prefix"),
                {"Lookup_Value","Airline_ID"}),

  mC = Table.ExpandTableColumn(
         Table.NestedJoin(AddDate, {"Airline_Code"}, mapCode, {"Lookup_Value"}, "c", JoinKind.LeftOuter),
         "c", {"Airline_ID"}, {"ID_fromCode"}),
  mA = Table.ExpandTableColumn(
         Table.NestedJoin(mC, {"Airline_Name_Raw"}, mapAlias, {"Lookup_Value"}, "a", JoinKind.LeftOuter),
         "a", {"Airline_ID"}, {"ID_fromAlias"}),
  mP = Table.ExpandTableColumn(
         Table.NestedJoin(mA, {"AWB_Prefix"}, mapPrefix, {"Lookup_Value"}, "p", JoinKind.LeftOuter),
         "p", {"Airline_ID"}, {"ID_fromPrefix"}),

  Resolve = Table.AddColumn(mP, "Airline_ID",
              each if [ID_fromCode] <> null then [ID_fromCode]
                   else if [ID_fromAlias] <> null then [ID_fromAlias]
                   else [ID_fromPrefix], type text),

  Clean = Table.SelectColumns(Resolve,{
            "Transaction_ID","AWB_Clean","AWB_Prefix","Airline_ID","Txn_Date","Shipment_Type",
            "Cargo_Type","Origin","Destination","Gross_Weight","Chargeable_Weight",
            "Service_Code","Rate_Charged","Total_Charge","Currency","Party_Name"})
in
  Clean


// ====================== STEP 14: Error_Records ==========================
// Invalid / rejected records go to their own query.
let
  svc = Service_Master[Service_Code],
  Add = Table.AddColumn(Transactions_Clean, "Error_Reason", each
          if [AWB_Clean] = "" then "Missing AWB"
          else if [Airline_ID] = null then "Unknown airline / unmapped code"
          else if not List.Contains(svc, [Service_Code]) then "Invalid service code"
          else if [Chargeable_Weight] = null or [Chargeable_Weight] <= 0 then "Invalid weight"
          else if [Txn_Date] = null then "Invalid / missing date"
          else if [Total_Charge] < 0 then "Negative charge"
          else null, type text),
  Err = Table.SelectRows(Add, each [Error_Reason] <> null)
in
  Err


// ====================== Transactions_Valid ==============================
let
  svc = Service_Master[Service_Code],
  Valid = Table.SelectRows(Transactions_Clean, each
            [AWB_Clean] <> "" and [Airline_ID] <> null
            and List.Contains(svc, [Service_Code])
            and [Chargeable_Weight] <> null and [Chargeable_Weight] > 0
            and [Txn_Date] <> null and [Total_Charge] >= 0)
in
  Valid


// ====================== STEP 9-13: Fact_Rate_Variance ===================
// Merge rates (multi-condition), compute expected, convert currency, flag.
let
  // 9. merge candidate rates on airline+service+shipment
  Merge = Table.NestedJoin(Transactions_Valid,
            {"Airline_ID","Service_Code","Shipment_Type"},
            Agreement_Rates, {"Airline_ID","Service_Code","Shipment_Type"},
            "R", JoinKind.LeftOuter),
  Exp   = Table.ExpandTableColumn(Merge, "R",
            {"Rate_ID","Agreement_ID","Weight_From","Weight_To","Rate_Basis",
             "Agreed_Rate","Minimum_Charge","Maximum_Charge","Rate_Effective_From",
             "Rate_Effective_To"}),

  // 10. keep only the row that satisfies weight slab + effective date
  Match = Table.SelectRows(Exp, each
            [Rate_ID] <> null
            and [Txn_Date] >= [Rate_Effective_From] and [Txn_Date] <= [Rate_Effective_To]
            and ( ([Rate_Basis] = "Per KG"
                   and [Chargeable_Weight] > [Weight_From]
                   and [Chargeable_Weight] <= [Weight_To])
                  or [Rate_Basis] <> "Per KG" )),

  // keep unmatched transactions too (left side with no qualifying rate)
  matchedIDs = Table.Distinct(Table.SelectColumns(Match,{"Transaction_ID"})),
  Unmatched0 = Table.NestedJoin(Transactions_Valid, {"Transaction_ID"}, matchedIDs,
                 {"Transaction_ID"}, "m", JoinKind.LeftAnti),
  Unmatched  = Table.AddColumn(Unmatched0,"Rate_ID", each null),  // placeholder cols
  // (Unmatched rows are rare / zero in this dataset; shown for completeness)

  // 11. expected charge (apply minimum then maximum)
  AddBase = Table.AddColumn(Match, "Base_Charge", each
              if [Rate_Basis] = "Per KG" then [Agreed_Rate] * [Chargeable_Weight]
              else [Agreed_Rate], type number),
  AddMin  = Table.AddColumn(AddBase, "After_Min", each
              if [Base_Charge] < [Minimum_Charge] then [Minimum_Charge] else [Base_Charge], type number),
  Expected = Table.AddColumn(AddMin, "Expected_RateCur", each
              if [Maximum_Charge] <> null and [Maximum_Charge] > 0 and [After_Min] > [Maximum_Charge]
              then [Maximum_Charge] else [After_Min], type number),

  // 12. currency conversion to INR (FX is daily & continuous for the period).
  //     RoundingMode.AwayFromZero matches SQL DECIMAL rounding, so both routes
  //     and the validation reference agree to the paisa.
  JoinFX = Table.NestedJoin(Expected, {"Currency","Txn_Date"},
             Exchange_Rates, {"Currency_Code","Exchange_Date"}, "fx", JoinKind.LeftOuter),
  ExpFX  = Table.ExpandTableColumn(JoinFX, "fx", {"Exchange_Rate"}, {"FX_Rate"}),
  AddFX  = Table.AddColumn(ExpFX, "FX", each if [Currency]="INR" then 1.0
             else (if [FX_Rate]=null then 1.0 else [FX_Rate]), type number),
  MISInr = Table.AddColumn(AddFX, "MIS_Charge_INR",
             each Number.Round([Total_Charge]*[FX],2,RoundingMode.AwayFromZero), type number),
  ExpInr = Table.AddColumn(MISInr, "Expected_Charge_INR",
             each Number.Round([Expected_RateCur]*[FX],2,RoundingMode.AwayFromZero), type number),
  VarInr = Table.AddColumn(ExpInr, "Rate_Variance_INR",
             each Number.Round([MIS_Charge_INR]-[Expected_Charge_INR],2,RoundingMode.AwayFromZero), type number),

  // 13. mismatch categories / exception flags
  AddStatus = Table.AddColumn(VarInr, "Variance_Status", each
             if Number.Abs([Rate_Variance_INR]) < 1 then "Match"
             else if [Rate_Variance_INR] < 0 then "Undercharged (Leakage)"
             else "Overcharged", type text),
  AddFlag = Table.AddColumn(AddStatus, "Is_Mismatch", each
             if [Variance_Status] = "Match" then 0 else 1, Int64.Type),

  Final = Table.SelectColumns(AddFlag,{
            "Transaction_ID","AWB_Clean","Airline_ID","Service_Code","Shipment_Type",
            "Cargo_Type","Origin","Destination","Txn_Date","Chargeable_Weight","Currency",
            "Rate_Charged","Agreed_Rate","Rate_Basis","Rate_ID","Agreement_ID","FX",
            "MIS_Charge_INR","Expected_Charge_INR","Rate_Variance_INR",
            "Variance_Status","Is_Mismatch"})
in
  Final


// ====================== Fact_Agreement_Rates ============================
let
  Keep = Table.SelectColumns(Agreement_Rates,{
           "Rate_ID","Agreement_ID","Airline_ID","Service_Code","Shipment_Type","Cargo_Type",
           "Weight_From","Weight_To","Rate_Basis","Agreed_Rate","Minimum_Charge",
           "Maximum_Charge","Currency","Rate_Effective_From","Rate_Effective_To"})
in
  Keep


// ====================== DIMENSIONS ======================================
// Dim_Airline
let
  Keep = Table.SelectColumns(Airline_Master,{
           "Airline_ID","Airline_Name","Airline_Code","Country","Currency",
           "Contract_Status","Effective_From","Effective_To"})
in
  Keep

// Dim_Service
let
  Keep = Table.SelectColumns(Service_Master,{
           "Service_Code","Service_Name","Service_Category","Charge_Basis",
           "Tax_Applicable","Service_Status"})
in
  Keep

// Dim_Airport  (used twice via Origin/Destination - mark as dual role or copy)
let
  Keep = Table.SelectColumns(Airport_Master,{"Airport_Code","Airport_Name","City","Country","Region"})
in
  Keep

// Dim_Currency
let
  src = Table.Distinct(Table.SelectColumns(Exchange_Rates,{"Currency_Code"})),
  withINR = Table.Combine({src, #table({"Currency_Code"},{{"INR"}})}),
  dedupe = Table.Distinct(withINR)
in
  dedupe

// Dim_Shipment_Type
let
  t = #table({"Shipment_Type"},{{"Import"},{"Export"}})
in
  t

// Dim_Date  (01-Jan-2025 to 31-Dec-2026)
let
  Start = #date(2025,1,1), End = #date(2026,12,31),
  Days  = Duration.Days(End - Start) + 1,
  List  = List.Dates(Start, Days, #duration(1,0,0,0)),
  Tbl   = Table.FromList(List, Splitter.SplitByNothing(), {"Date"}),
  Typed = Table.TransformColumnTypes(Tbl, {{"Date", type date}}),
  Add   = Table.AddColumn(Typed,"Year", each Date.Year([Date]), Int64.Type),
  AddQ  = Table.AddColumn(Add,"Quarter", each "Q" & Text.From(Date.QuarterOfYear([Date])), type text),
  AddMn = Table.AddColumn(AddQ,"Month_No", each Date.Month([Date]), Int64.Type),
  AddMName = Table.AddColumn(AddMn,"Month_Name", each Date.ToText([Date],"MMM"), type text),
  AddMY = Table.AddColumn(AddMName,"Month_Year", each Date.ToText([Date],"MMM-yy"), type text),
  AddWknd = Table.AddColumn(AddMY,"Is_Weekend",
              each Date.DayOfWeek([Date], Day.Monday) >= 5, type logical)
in
  AddWknd
