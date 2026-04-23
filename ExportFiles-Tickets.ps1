# =============================================================================
# ExportFiles-Tickets.ps1
# Downloads file attachments for all tickets from HarmonyPSA.
# =============================================================================

$site        = "jonasleisure.harmonypsa.com"
$apiKey      = $env:HARMONYPSA_API_KEY   # Set via environment variable: $env:HARMONYPSA_API_KEY = "your_key"
$outputDir   = "C:\temp\HarmonyPSAExtract\TicketFiles"

$ticketsURL      = "https://$site/webapi/v1.4/tickets/ticketsreport?api_key=$apiKey"
$filesURL        = "https://$site/webapi/v1.4/files/getfilesforentity?api_key=$apiKey"
$downloadFileUrl = "https://$site/webapi/v1.4/files/downloadfile?api_key=$apiKey"

$gridcolumns = "ID,RefNumber,TotalRows"
$filters     = @(
    #@{ field = "RefNumber"; op = "eq"; data = "#20231026.1" }
)
$pageSize = 50
$pageNo   = 1

# Ensure base output directory exists
If (!(Test-Path -PathType Container $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir | Out-Null
}

function Download-TicketFiles($entityID, $downloadPath) {
    $requestUri = "$filesURL&parentType=Ticket&parentId=$entityID&resultType=Json"

    try {
        $files = Invoke-WebRequest -Uri $requestUri -Method GET -ContentType "application/json" -ErrorAction Stop | ConvertFrom-Json
    } catch {
        Write-Warning "Could not retrieve file list for ticket ID ${entityID}: $_"
        return
    }

    Start-Sleep -Milliseconds 600

    if (!$files -or $files.Count -eq 0) {
        Write-Host "  No files found."
        return
    }

    $fileCount = $files.Count
    Write-Host "  $fileCount file(s) found."

    # Create ticket download folder once, before iterating files
    If (!(Test-Path -PathType Container $downloadPath)) {
        New-Item -ItemType Directory -Path $downloadPath | Out-Null
    }

    $webClient = New-Object System.Net.WebClient
    try {
        foreach ($file in $files) {
            $fileID      = $file.ID
            $fileName    = $file.UrlText
            $downloadUrl = "$downloadFileUrl&fileID=$fileID"
            $filePath    = "$downloadPath\$fileName"

            try {
                $webClient.DownloadFile($downloadUrl, $filePath)
                Write-Host "  Downloaded: $fileName"
            } catch {
                Write-Warning "  Failed to download file '$fileName' (ID: $fileID): $_"
            }

            Start-Sleep -Milliseconds 500
        }
    } finally {
        $webClient.Dispose()
    }
}

$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

# --- First request: get total row count ---
$data = @{
    pageno      = $pageNo
    pagesize    = 1
    resulttype  = "Json"
    gridcolumns = $gridcolumns
    sortcolumn  = "RefNumber"
    filters     = $filters
} | ConvertTo-Json

try {
    $result     = Invoke-WebRequest -Uri $ticketsURL -Method POST -Body $data -ContentType "application/json" -ErrorAction Stop | ConvertFrom-Json
    $totalRows  = $result[0].TotalRows
    $totalPages = [math]::Ceiling($totalRows / $pageSize)
    Write-Host "$totalRows ticket(s) found across $totalPages page(s)."
} catch {
    Write-Error "Failed to retrieve ticket count: $_"
    exit 1
}

# --- Page through all tickets and download files ---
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
        $tickets = Invoke-WebRequest -Uri $ticketsURL -Method POST -Body $data -ContentType "application/json" -ErrorAction Stop | ConvertFrom-Json
    } catch {
        Write-Error "Failed to retrieve tickets on page ${pageNo}: $_"
        exit 1
    }

    foreach ($ticket in $tickets) {
        $ticketRef  = $ticket.RefNumber
        $ticketPath = "$outputDir\$ticketRef"
        Write-Host "Processing ticket: $ticketRef"
        Download-TicketFiles $ticket.ID $ticketPath
    }

    $pageNo++
}

$stopwatch.Stop()
Write-Host "Download complete. Files saved to: $outputDir"
Write-Host "Elapsed time: $($stopwatch.Elapsed)"
