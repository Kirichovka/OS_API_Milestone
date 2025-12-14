$ErrorActionPreference = 'Stop'
Set-StrictMode -Off

$script:Here       = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path } # ...\api\Source\pagespeed_google
$script:SourceRoot = Split-Path -Parent $script:Here                                                               # ...\api\Source
$script:ApiRoot    = Split-Path -Parent $script:SourceRoot                                                          # ...\api
$script:ReportDir  = Join-Path $script:ApiRoot 'report\files'                                                       # ...\api\report\files
$script:KeyPath    = Join-Path $script:ApiRoot 'Key\pagespeed_google_key.txt'                                       # ...\api\Key\pagespeed_google_key.txt

function Get-PageSpeedKey {
    param([string]$Path = $script:KeyPath)

    if (-not (Test-Path -LiteralPath $Path)) { throw "PageSpeed key not found: $Path" }
    $k = (Get-Content -LiteralPath $Path -Raw).Trim()
    if (-not $k) { throw "Key file is empty: $Path" }
    $k
}

function Get-DistributionStats {
    param(
        [Parameter(Mandatory)] $data,
        [Parameter(Mandatory)] [string]$MetricName,
        [string]$Unit = ''
    )

    $stats = [ordered]@{}
    $dist = $data.loadingExperience.metrics.$MetricName.distributions

    if (-not $dist) { return $stats }

    foreach ($item in $dist) {
        $max = $null
        $min = $null
        try { $max = $item.max } catch {}
        try { $min = $item.min } catch {}

        $label = $null
        if ($null -ne $max) { $label = "<$max$Unit" }
        elseif ($null -ne $min) { $label = ">$min$Unit" }
        else { continue }

        $p = 0
        try { $p = [double]$item.proportion } catch { $p = 0 }
        $stats[$label] = ('{0:0.00}%' -f ($p * 100))
    }

    $stats
}

function Get-LighthouseScore {
    param($data, [string]$CategoryId)

    try {
        $s = $data.lighthouseResult.categories.$CategoryId.score
        if ($null -eq $s) { return $null }
        return [math]::Round(([double]$s) * 100)
    } catch {
        return $null
    }
}

function Save-PageSpeedReport {
    param(
        [Parameter(Mandatory)][string]$Website,
        [Parameter(Mandatory)][ValidateSet('mobile','desktop')][string]$Strategy,
        [Parameter(Mandatory)]$Data
    )

    if (-not (Test-Path -LiteralPath $script:ReportDir)) {
        New-Item -Path $script:ReportDir -ItemType Directory -Force | Out-Null
    }

    $Myhost = $null
    $u = $null

    $w = ($Website | Out-String).Trim()

    if ([Uri]::TryCreate($w, [UriKind]::Absolute, [ref]$u) -and $u.Host) {
        $Myhost = $u.Host
    } else {
        # fallback: убираем схему и всё после / ? #
        $Myhost = ($w -replace '^\s*https?://', '') -replace '[/\?#].*$', ''
        $Myhost = $Myhost.Trim()
    }

    if (-not $Myhost) { throw "Could not determine host from Website: '$Website'" }


    $safe = ($Myhost -replace '[^a-zA-Z0-9\.\-]', '_')
    $ts   = (Get-Date).ToString('yyyyMMdd_HHmmss')

    $report = [ordered]@{
        type     = 'pagespeed'
        website  = $Website
        strategy = $Strategy
        fetchedAt= (Get-Date).ToString('s')
        scores   = [ordered]@{
            performance    = (Get-LighthouseScore -data $Data -CategoryId 'performance')
            accessibility  = (Get-LighthouseScore -data $Data -CategoryId 'accessibility')
            bestPractices  = (Get-LighthouseScore -data $Data -CategoryId 'best-practices')
            seo            = (Get-LighthouseScore -data $Data -CategoryId 'seo')
            pwa            = (Get-LighthouseScore -data $Data -CategoryId 'pwa')
        }
        metrics = [ordered]@{
            lcp = (Get-DistributionStats -data $Data -MetricName 'LARGEST_CONTENTFUL_PAINT_MS' -Unit 'ms')
            inp = (Get-DistributionStats -data $Data -MetricName 'INTERACTION_TO_NEXT_PAINT' -Unit 'ms')
            cls = (Get-DistributionStats -data $Data -MetricName 'CUMULATIVE_LAYOUT_SHIFT_SCORE')
        }
    }

    $file = Join-Path $script:ReportDir ("pagespeed_{0}_{1}_{2}.json" -f $safe, $Strategy, $ts)
    ($report | ConvertTo-Json -Depth 10) | Out-File -LiteralPath $file -Encoding utf8

    (Resolve-Path -LiteralPath $file).Path
}

function Run-PageSpeed {
    param(
        [Parameter(Mandatory)][string]$Website,
        [ValidateSet('mobile','desktop')][string]$Strategy = 'mobile',
        [string]$KeyPath = $script:KeyPath
    )

    $apiKey = "AIzaSyCPDU9cy5Uk_K9Uq0lmvRBws_dp1P6f_AA"

    $encUrl = [Uri]::EscapeDataString($Website)
    $uri = "https://www.googleapis.com/pagespeedonline/v5/runPagespeed?url=$encUrl&strategy=$Strategy&key=$apiKey"

    try {
        $data = Invoke-RestMethod -Method Get -Uri $uri
    } catch {
        $msg = $_.Exception.Message

        if ($_.ErrorDetails -and $_.ErrorDetails.Message) {
            try {
                $err = $_.ErrorDetails.Message | ConvertFrom-Json -Depth 50
                if ($err.error -and $err.error.message) { $msg = $err.error.message }
            } catch {}
        }

        if ($msg -match 'Quota exceeded|RESOURCE_EXHAUSTED|rateLimitExceeded') {
            throw "PageSpeed: Quota/limit exceeded. $msg"
        }

        throw "PageSpeed: $msg"
    }

    Save-PageSpeedReport -Website $Website -Strategy $Strategy -Data $data
}
