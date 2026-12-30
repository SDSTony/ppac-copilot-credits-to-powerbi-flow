(SourceFiles as table, SnapshotFolderUrl as text, ReportName as text) as table =>
let
    DateColumn = if ReportName = "FeatureDetailsPerResource" then "ConsumptionDate" else "BilledDate",
    Required = if ReportName = "FeatureDetailsPerResource" then
        {"ConsumptionDate", "EnvironmentID", "ResourceID", "BilledCredits", "NonBilledCredits"}
        else if ReportName = "BillingDetailsPerEnvironment" then
        {"BilledDate", "EnvironmentID", "CapacityPackCreditsConsumed", "PayGoConsumedQuantity"}
        else error "Unknown licensing report.",
    Types = if ReportName = "FeatureDetailsPerResource" then
        {{"BilledCredits", type number}, {"NonBilledCredits", type number}}
        else {{"CapacityPackCreditsConsumed", type number}, {"PayGoConsumedQuantity", type number}},
    Files = Table.Buffer(Table.SelectRows(
        SourceFiles,
        each [Folder Path] = SnapshotFolderUrl
    )),
    ManifestFiles = Table.SelectRows(Files, each Text.EndsWith([Name], "_manifest.json")),
    Manifests = List.Transform(Table.ToRecords(ManifestFiles), each
        let
            M = Json.Document([Content]),
            Start = Date.FromText(M[startDate], [Format = "yyyy-MM-dd", Culture = "en-US"]),
            End = Date.FromText(M[endDate], [Format = "yyyy-MM-dd", Culture = "en-US"])
        in
            if M[granularity] <> "Daily" or M[format] <> "csv"
                or End < Start or not List.Contains(M[reports], ReportName) then
                error "Invalid manifest: report, format, granularity or coverage mismatch."
            else [
                SnapshotId = M[snapshotId],
                CapturedUtc = DateTimeZone.FromText(M[capturedUtc]),
                Dates = List.Dates(Start, Duration.Days(End - Start) + 1, #duration(1, 0, 0, 0))
            ]
    ),
    ManifestTable = if List.IsEmpty(Manifests) then
        error "No committed usage snapshots found. Ingestion must succeed before refresh."
        else Table.FromRecords(Manifests),
    Coverage = Table.ExpandListColumn(ManifestTable, "Dates"),
    LatestByDate = Table.Group(Coverage, {"Dates"}, {
        {"Latest", each Table.First(Table.Sort(_, {
            {"CapturedUtc", Order.Descending}, {"SnapshotId", Order.Descending}
        })), type record}
    }),
    Selected = Table.ExpandRecordColumn(LatestByDate, "Latest",
        {"SnapshotId", "CapturedUtc"}, {"SnapshotId", "CapturedUtc"}),
    AssignedDates = Table.Group(Selected, {"SnapshotId", "CapturedUtc"}, {
        {"AuthoritativeDates", each [Dates], type list}
    }),
    ReadSnapshot = (Snapshot as record) as table =>
        let
            Name = Snapshot[SnapshotId] & "_" & ReportName & ".csv",
            Matches = Table.SelectRows(Files, each [Name] = Name),
            Raw = if Table.RowCount(Matches) <> 1 then
                error "A committed manifest references a missing or ambiguous report file."
                else Binary.Buffer(Matches{0}[Content]),
            IsGzip = Binary.Length(Raw) >= 2 and
                Binary.ToList(Binary.Range(Raw, 0, 2)) = {31, 139},
            Payload = if IsGzip then Binary.Decompress(Raw, Compression.GZip) else Raw,
            Csv = Table.PromoteHeaders(
                Csv.Document(Payload, [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]),
                [PromoteAllScalars = true]
            ),
            Checked = if List.IsEmpty(List.Difference(Required, Table.ColumnNames(Csv))) then
                Csv else error "Licensing report schema changed or a required column is missing.",
            Dated = Table.TransformColumns(Checked, {
                {DateColumn, each
                    if _ = null or Text.Trim(_) = "" then error "Missing daily consumption date."
                    else Date.From(DateTime.FromText(_, [Culture = "en-US"])), type date}
            }),
            Typed = Table.TransformColumnTypes(Dated, Types, "en-US"),
            RequiredNumbers = List.Transform(Types, each _{0}),
            CheckedNumbers = if Table.RowCount(Table.SelectRows(Typed, (R) =>
                List.AnyTrue(List.Transform(RequiredNumbers, (C) => Record.Field(R, C) = null))
            )) > 0 then error "A required credit quantity is null." else Typed,
            CurrentRows = Table.SelectRows(CheckedNumbers, each
                List.Contains(Snapshot[AuthoritativeDates], Record.Field(_, DateColumn))),
            WithCaptured = Table.AddColumn(CurrentRows, "SourceCapturedUtc", each Snapshot[CapturedUtc], type datetimezone),
            WithSnapshot = Table.AddColumn(WithCaptured, "SourceSnapshotId", each Snapshot[SnapshotId], type text)
        in
            WithSnapshot,
    Result = Table.Combine(List.Transform(Table.ToRecords(AssignedDates), each ReadSnapshot(_)))
in
    Result
