# Semantic Model Technical Blueprint: OracleERP_Analytics

- **Workspace:** Local Projects
- **Tables:** 7 | **DAX Measures:** 11 | **Upstream Sources:** 5

## 1. Data Sources & Native SQL (5)

- **Rows typed into Power Query (Enter data)** (Entered Data (Manual Table))
- **SALESDEMO/VW_DIM_CUSTOMER** (Oracle)
- **SALESDEMO/VW_DIM_PRODUCT** (Oracle)
- **SALESDEMO/VW_FACT_SALES** (Oracle)
- **SALESDEMO/VW_INVENTORY_POSITION** (Oracle)

## 3. Model Tables & Columns (7)

### Table: `_Measures` (import)
- `Placeholder` (`int64`)

```m
let

  Source = Table.FromRows(Json.Document(Binary.Decompress(Binary.FromText("i45WMlSKjQUA", BinaryEncoding.Base64), Compression.Deflate)), let _t = ((type nullable text) meta [Serialized.Text = true]) in type table [Placeholder = _t]),

  #"Changed column type" = Table.TransformColumnTypes(Source, {{"Placeholder", Int64.Type}}, "en-US")

in

  #"Changed column type"
```

### Table: `DimDate` (import)
- `Date` (`dateTime`) - Usage: Key, DAX (1)
- `Year` (`int64`)
- `QuarterNumber` (`int64`)
- `Quarter` (`string`)
- `MonthNumber` (`int64`) - Usage: SortBy
- `MonthName` (`string`)
- `YearMonth` (`string`)
- `YearMonthSort` (`int64`) - Usage: SortBy

```m
let

    MinDate = Date.StartOfYear(

        Date.From(

            List.Min({

                List.Min(VW_FACT_SALES[ORDER_DATE]),

                List.Min(VW_INVENTORY_POSITION[SNAPSHOT_DATE])

            })

        )

    ),

    MaxDate = Date.EndOfYear(

        Date.From(

            List.Max({

                List.Max(VW_FACT_SALES[ORDER_DATE]),

                List.Max(VW_INVENTORY_POSITION[SNAPSHOT_DATE])

            })

        )

    ),

    DayCount = Duration.Days(MaxDate - MinDate) + 1,

    DateList = List.Dates(MinDate, DayCount, #duration(1, 0, 0, 0)),

    ToTable = Table.FromList(DateList, Splitter.SplitByNothing(), {"Date"}, null, ExtraValues.Error),

    TypedDate = Table.TransformColumnTypes(ToTable, {{"Date", type date}}),

    AddYear = Table.AddColumn(TypedDate, "Year", each Date.Year([Date]), Int64.Type),

    AddQuarterNum = Table.AddColumn(AddYear, "QuarterNumber", each Date.QuarterOfYear([Date]), Int64.Type),

    AddQuarter = Table.AddColumn(AddQuarterNum, "Quarter", each "Q" & Text.From([QuarterNumber]), type text),

    AddMonthNum = Table.AddColumn(AddQuarter, "MonthNumber", each Date.Month([Date]), Int64.Type),

    AddMonthName = Table.AddColumn(AddMonthNum, "MonthName", each Date.ToText([Date], "MMM"), type text),

    AddYearMonth = Table.AddColumn(AddMonthName, "YearMonth", each Date.ToText([Date], "yyyy-MM"), type text),

    AddYearMonthSort = Table.AddColumn(AddYearMonth, "YearMonthSort", each [Year] * 100 + [MonthNumber], Int64.Type)

in

    AddYearMonthSort
```

### Table: `DimTerritory` (import)
- `TERRITORY_ID` (`int64`) - Usage: Key
- `TERRITORY_CODE` (`string`)
- `TERRITORY_NAME` (`string`)
- `REGION_NAME` (`string`)

```m
let

    Source = Oracle.Database(pOracleServer, [HierarchicalNavigation=true]),

    NavSchema = Source{[Schema = "SALESDEMO"]}[Data],

    NavView = NavSchema{[Name = "VW_DIM_CUSTOMER"]}[Data],

    KeepCols = Table.SelectColumns(NavView, {"TERRITORY_ID", "TERRITORY_CODE", "TERRITORY_NAME", "REGION_NAME"}),

    DistinctRows = Table.Distinct(KeepCols, {"TERRITORY_ID"}),

    Typed = Table.TransformColumnTypes(DistinctRows, {

        {"TERRITORY_ID", Int64.Type},

        {"TERRITORY_CODE", type text},

        {"TERRITORY_NAME", type text},

        {"REGION_NAME", type text}

    }),

    Sorted = Table.Sort(Typed, {{"TERRITORY_ID", Order.Ascending}})

in

    Sorted
```

### Table: `VW_DIM_CUSTOMER` (import)
- `CUSTOMER_ID` (`int64`) - Usage: Key
- `CUSTOMER_CODE` (`string`)
- `CUSTOMER_NAME` (`string`)
- `SEGMENT` (`string`)
- `CITY` (`string`)
- `CREDIT_LIMIT` (`decimal`)
- `ACCOUNT_OPENED_DATE` (`dateTime`)

```m
let

    Source = Oracle.Database(pOracleServer, [HierarchicalNavigation=true]),

    #"Navigation 1" = Source{[Schema = "SALESDEMO"]}[Data],

    #"Navigation 2" = #"Navigation 1"{[Name = "VW_DIM_CUSTOMER"]}[Data],

    RemovedRedundantCols = Table.RemoveColumns(#"Navigation 2", {"TERRITORY_ID", "TERRITORY_CODE", "TERRITORY_NAME", "REGION_NAME"}),

    Typed = Table.TransformColumnTypes(RemovedRedundantCols, {

        {"CUSTOMER_ID", Int64.Type},

        {"CUSTOMER_CODE", type text},

        {"CUSTOMER_NAME", type text},

        {"SEGMENT", type text},

        {"CITY", type text},

        {"CREDIT_LIMIT", Currency.Type},

        {"ACCOUNT_OPENED_DATE", type date}

    })

in

    Typed
```

### Table: `VW_DIM_PRODUCT` (import)
- `PRODUCT_ID` (`int64`) - Usage: Key
- `SKU` (`string`)
- `PRODUCT_NAME` (`string`)
- `CATEGORY` (`string`)
- `SUB_CATEGORY` (`string`)
- `UNIT_COST` (`decimal`)
- `UNIT_PRICE` (`decimal`)
- `LIST_MARGIN_PCT` (`double`)
- `REORDER_POINT` (`int64`)
- `LEAD_TIME_DAYS` (`int64`)
- `IS_ACTIVE` (`string`)

```m
let

    Source = Oracle.Database(pOracleServer, [HierarchicalNavigation=true]),

    #"Navigation 1" = Source{[Schema = "SALESDEMO"]}[Data],

    #"Navigation 2" = #"Navigation 1"{[Name = "VW_DIM_PRODUCT"]}[Data],

    Typed = Table.TransformColumnTypes(#"Navigation 2", {

        {"PRODUCT_ID", Int64.Type},

        {"SKU", type text},

        {"PRODUCT_NAME", type text},

        {"CATEGORY", type text},

        {"SUB_CATEGORY", type text},

        {"UNIT_COST", Currency.Type},

        {"UNIT_PRICE", Currency.Type},

        {"LIST_MARGIN_PCT", type number},

        {"REORDER_POINT", Int64.Type},

        {"LEAD_TIME_DAYS", Int64.Type},

        {"IS_ACTIVE", type text}

    })

in

    Typed
```

### Table: `VW_FACT_SALES` (import)
- `ORDER_LINE_ID` (`int64`)
- `ORDER_ID` (`int64`)
- `ORDER_NUMBER` (`string`)
- `LINE_NUMBER` (`int64`)
- `ORDER_DATE` (`dateTime`) - Usage: Key
- `SHIP_DATE` (`dateTime`)
- `ORDER_STATUS` (`string`)
- `CUSTOMER_ID` (`int64`) - Usage: Key
- `TERRITORY_ID` (`int64`) - Usage: Key
- `PRODUCT_ID` (`int64`) - Usage: Key
- `QUANTITY` (`int64`) - Usage: DAX (1)
- `UNIT_PRICE` (`decimal`)
- `DISCOUNT_PCT` (`double`)
- `UNIT_COST` (`decimal`)
- `GROSS_REVENUE` (`decimal`)
- `NET_REVENUE` (`decimal`) - Usage: DAX (1)
- `TOTAL_COST` (`decimal`) - Usage: DAX (1)
- `GROSS_PROFIT` (`decimal`) - Usage: DAX (1)

```m
let

    Source = Oracle.Database(pOracleServer, [HierarchicalNavigation=true]),

    #"Navigation 1" = Source{[Schema = "SALESDEMO"]}[Data],

    #"Navigation 2" = #"Navigation 1"{[Name = "VW_FACT_SALES"]}[Data],

    Typed = Table.TransformColumnTypes(#"Navigation 2", {

        {"ORDER_LINE_ID", Int64.Type},

        {"ORDER_ID", Int64.Type},

        {"ORDER_NUMBER", type text},

        {"LINE_NUMBER", Int64.Type},

        {"ORDER_DATE", type date},

        {"SHIP_DATE", type date},

        {"ORDER_STATUS", type text},

        {"CUSTOMER_ID", Int64.Type},

        {"TERRITORY_ID", Int64.Type},

        {"PRODUCT_ID", Int64.Type},

        {"QUANTITY", Int64.Type},

        {"UNIT_PRICE", Currency.Type},

        {"DISCOUNT_PCT", type number},

        {"UNIT_COST", Currency.Type},

        {"GROSS_REVENUE", Currency.Type},

        {"NET_REVENUE", Currency.Type},

        {"TOTAL_COST", Currency.Type},

        {"GROSS_PROFIT", Currency.Type}

    })

in

    Typed
```

### Table: `VW_INVENTORY_POSITION` (import)
- `INVENTORY_ID` (`int64`)
- `SNAPSHOT_DATE` (`dateTime`) - Usage: Key, DAX (3)
- `PRODUCT_ID` (`int64`) - Usage: Key
- `ON_HAND_QTY` (`int64`)
- `RESERVED_QTY` (`int64`)
- `AVAILABLE_QTY` (`int64`)
- `ON_ORDER_QTY` (`int64`)
- `UNIT_COST` (`decimal`)
- `INVENTORY_VALUE` (`decimal`) - Usage: DAX (1)
- `REORDER_POINT` (`int64`)
- `BELOW_REORDER_FLAG` (`int64`) - Usage: DAX (1)
- `TRAILING_60D_UNITS` (`int64`)
- `AVG_DAILY_USAGE` (`double`)
- `DAYS_OF_COVER` (`double`) - Usage: DAX (1)
- `IS_LATEST_SNAPSHOT` (`string`)

```m
let

    Source = Oracle.Database(pOracleServer, [HierarchicalNavigation=true]),

    #"Navigation 1" = Source{[Schema = "SALESDEMO"]}[Data],

    #"Navigation 2" = #"Navigation 1"{[Name = "VW_INVENTORY_POSITION"]}[Data],

    RemovedRedundantCols = Table.RemoveColumns(#"Navigation 2", {"SKU", "PRODUCT_NAME", "CATEGORY"}),

    Typed = Table.TransformColumnTypes(RemovedRedundantCols, {

        {"INVENTORY_ID", Int64.Type},

        {"SNAPSHOT_DATE", type date},

        {"PRODUCT_ID", Int64.Type},

        {"ON_HAND_QTY", Int64.Type},

        {"RESERVED_QTY", Int64.Type},

        {"AVAILABLE_QTY", Int64.Type},

        {"ON_ORDER_QTY", Int64.Type},

        {"UNIT_COST", Currency.Type},

        {"INVENTORY_VALUE", Currency.Type},

        {"REORDER_POINT", Int64.Type},

        {"BELOW_REORDER_FLAG", Int64.Type},

        {"TRAILING_60D_UNITS", Int64.Type},

        {"AVG_DAILY_USAGE", type number},

        {"DAYS_OF_COVER", type number},

        {"IS_LATEST_SNAPSHOT", type text}

    })

in

    Typed
```

## 4. DAX Measure Catalog (11)

### `[Average Inventory]` (Table: `_Measures`)

```dax
AVERAGEX(

    VALUES(VW_INVENTORY_POSITION[SNAPSHOT_DATE]),

    [Snapshot Inventory Value]

)
```

### `[COGS]` (Table: `_Measures`)

```dax
SUM(VW_FACT_SALES[TOTAL_COST])
```

### `[Days of Cover]` (Table: `_Measures`)

```dax
VAR LatestSnap = MAX(VW_INVENTORY_POSITION[SNAPSHOT_DATE])

RETURN

    CALCULATE(

        AVERAGE(VW_INVENTORY_POSITION[DAYS_OF_COVER]),

        VW_INVENTORY_POSITION[SNAPSHOT_DATE] = LatestSnap

    )
```

### `[Gross Margin %]` (Table: `_Measures`)

```dax
DIVIDE([Gross Profit], [Revenue])
```

### `[Gross Profit]` (Table: `_Measures`)

```dax
SUM(VW_FACT_SALES[GROSS_PROFIT])
```

### `[Inventory Turnover]` (Table: `_Measures`)

```dax
DIVIDE([COGS], [Average Inventory])
```

### `[Revenue]` (Table: `_Measures`)

```dax
SUM(VW_FACT_SALES[NET_REVENUE])
```

### `[Snapshot Inventory Value]` (Table: `_Measures`)

```dax
SUM(VW_INVENTORY_POSITION[INVENTORY_VALUE])
```

### `[Stockout Risk (SKUs)]` (Table: `_Measures`)

```dax
VAR LatestSnap = MAX(VW_INVENTORY_POSITION[SNAPSHOT_DATE])

RETURN

    CALCULATE(

        SUM(VW_INVENTORY_POSITION[BELOW_REORDER_FLAG]),

        VW_INVENTORY_POSITION[SNAPSHOT_DATE] = LatestSnap

    )
```

### `[Units Sold]` (Table: `_Measures`)

```dax
SUM(VW_FACT_SALES[QUANTITY])
```

### `[YoY Revenue Growth]` (Table: `_Measures`)

```dax
VAR PriorYearRev = CALCULATE([Revenue], SAMEPERIODLASTYEAR(DimDate[Date]))

RETURN

    DIVIDE([Revenue] - PriorYearRev, PriorYearRev)
```
