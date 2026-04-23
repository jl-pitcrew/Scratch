# =============================================================================
# ExportTicketsUpdates.ps1
# Exports ticket activity/comments from HarmonyPSA to CSV.
# =============================================================================

$site       = "jonasleisure.harmonypsa.com"
$apiKey     = $env:HARMONYPSA_API_KEY   # Set via environment variable: $env:HARMONYPSA_API_KEY = "your_key"
$apiAction  = "tickets/ticketactivity"
$outputDir  = "C:\temp\HarmonyPSAExtract"
$outputFile = "$outputDir\TicketActivity.csv"

$apiURL      = "https://$site/webapi/v1.4/$apiAction" + "?api_key=$apiKey"
$gridcolumns = "RefNumber,AddedDate,Comment,User,TotalRows"
$filters     = @(
    @{ field = "Comment"; op = "isnotemptyandnull" }
)
$pageSize = 50
$pageNo   = 1

# Ensure output directory exists
If (!(Test-Path -PathType Container $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir | Out-Null
}

# Remove existing output file to prevent appending to stale data on re-run
If (Test-Path $outputFile) {
    Remove-Item $outputFile
}

$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
Write-Host "Connecting to: $apiURL"

# --- First page: get total row count ---
$data = @{
    pageno      = $pageNo
    pagesize    = $pageSize
    resulttype  = "Json"
    gridcolumns = $gridcolumns
    sortcolumn  = "RefNumber"
    filters     = $filters
} | ConvertTo-Json

try {
    Write-Host "Exporting page $pageNo"
    $result     = Invoke-WebRequest -Uri $apiURL -Method POST -Body $data -ContentType "application/json" -ErrorAction Stop | ConvertFrom-Json
    $totalRows  = $result[0].TotalRows
    $totalPages = [math]::Ceiling($totalRows / $pageSize)
    Write-Host "$totalRows records found across $totalPages page(s)."
    $result | Export-Csv -Path $outputFile -NoTypeInformation
    $pageNo++
} catch {
    Write-Error "Failed on page ${pageNo}: $_"
    exit 1
}

# --- Remaining pages ---
while ($pageNo -le $totalPages) {
    $data = @{
        pageno      = $pageNo
        pagesize    = $pageSize
        resulttype  = "Json"
        gridcolumns = $gridcolumns
        sortcolumn  = "RefNumber"
        filters     = $filters
    } | ConvertTo-Json

    try {
        Write-Host "Exporting page $pageNo of $totalPages"
        $result = Invoke-WebRequest -Uri $apiURL -Method POST -Body $data -ContentType "application/json" -ErrorAction Stop | ConvertFrom-Json
        $result | Export-Csv -Path $outputFile -NoTypeInformation -Append
    } catch {
        Write-Error "Failed on page ${pageNo}: $_"
        exit 1
    }

    $pageNo++
}

$stopwatch.Stop()
Write-Host "Export complete. File saved to: $outputFile"
Write-Host "Elapsed time: $($stopwatch.Elapsed)"
