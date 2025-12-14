$ErrorActionPreference = 'Stop'
Set-StrictMode -Off

# Resolve script directory (file or interactive run)
$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }

# Fetches HTTP header security scan summary via MDN HTTP Observatory (v2)
# Ensures the report directory exists
# Saves the API response as a JSON file and returns the file path
function Save-SecurityHeadersReport {
    param(
        [Parameter(Mandatory)]
        [string]$Website
    )

    try { $u = [Uri]$Website } catch { throw "Invalid URL: $Website" }
    if (-not $u.Host) { throw "Invalid URL: $Website" }

    $webHost = $u.Host
    $qHost   = [Uri]::EscapeDataString($webHost)
    $url     = "https://observatory-api.mdn.mozilla.net/api/v2/scan?host=$qHost"

    $data = Invoke-RestMethod -Method Post -Uri $url -ErrorAction Stop -Headers @{
        'User-Agent' = 'Mozilla/5.0'
        'Accept'     = 'application/json'
    }

    if ($null -eq $data -or $data.PSObject.Properties.Count -eq 0) {
        throw "Observatory API returned an empty response for $($webHost)."
    }

    if (($data.PSObject.Properties.Name -contains 'error') -and $data.error) {
        $msg = if ($data.PSObject.Properties.Name -contains 'message' -and $data.message) { $data.message } else { $data.error }
        throw "Observatory API error for $($webHost): $msg"
    }

    $projectRoot = [IO.Path]::GetFullPath((Join-Path $scriptDir '..\..'))
    $dir = Join-Path $projectRoot 'report\files'

    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -Path $dir -ItemType Directory -Force | Out-Null
    }

    $safeName = ($webHost -replace '[^a-zA-Z0-9\-\.]', '_')
    $file = Join-Path $dir "observatory_$safeName.json"

    ($data | ConvertTo-Json -Depth 50) | Set-Content -LiteralPath $file -Encoding utf8
    return $file
}
