$ErrorActionPreference = 'Stop'
Set-StrictMode -Off

$script:Here       = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }  # ...\api\Source\ChatGPT
$script:SourceRoot = Split-Path -Parent $script:Here                                                               # ...\api\Source
$script:ApiRoot    = Split-Path -Parent $script:SourceRoot                                                          # ...\api
$script:KeyPath    = Join-Path $script:ApiRoot 'Key\openAI.txt'                                                     # ...\api\Key\openAI.txt
$script:ReportRoot = Join-Path $script:ApiRoot 'report'                                                             # ...\api\report
$script:ReportDir  = Join-Path $script:ReportRoot 'files'                                                           # ...\api\report\files

function Get-OpenAIKey 
{
    param([string]$Path = $script:KeyPath)

    $k = (Get-Content -LiteralPath $Path -Raw).Trim()
    
    $k
}


function Get-ResponseOutputText
{
    param([Parameter(Mandatory)]$Resp)

    try 
    {
        if ($Resp.PSObject.Properties.Name -contains 'output_text' -and $Resp.output_text) 
        {
            return ($Resp.output_text | Out-String).Trim()
        }
    } 
    catch {}

    try 
    {
        $texts = @()
        foreach ($item in ($Resp.output | Where-Object { $_.type -eq 'message' })) 
        {
            foreach ($c in ($item.content | Where-Object { $_.type -eq 'output_text' })) 
            {
                if ($c.text) 
                { 
                    $texts += $c.text 
                }
            }
        }

        $t = ($texts -join "`n").Trim()

        if ($t) 
        {
            return $t 
        }
    } catch {}

    throw "The OpenAI response contains no text (output_text)."
}

function Invoke-OpenAIText
{
    param(
        [Parameter(Mandatory)][string]$Text,
        [string]$Model = 'gpt-5.2',
        [int]$Depth = 30,
        [int]$MaxOutputTokens = 7000,
        [string]$KeyPath = $script:KeyPath
    )

    try 
    {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    } 
    catch {}

    $apiKey = Get-OpenAIKey -Path $KeyPath
    $uri = 'https://api.openai.com/v1/responses'

    $body = @{
        model             = $Model
        input             = $Text
        max_output_tokens = $MaxOutputTokens
    }

    try 
    {
        $resp = Invoke-RestMethod -Method Post -Uri $uri `
            -Headers @{ Authorization = "Bearer $apiKey" } `
            -ContentType 'application/json' `
            -Body ($body | ConvertTo-Json -Depth $Depth)
    } 
    catch 
    {
        $msg = $_.Exception.Message
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) 
        {
            try 
            {
                $err = $_.ErrorDetails.Message | ConvertFrom-Json -Depth 50
                if ($err.error -and $err.error.message)
                {
                    $msg = $err.error.message 
                }
                else 
                {
                    $msg = $_.ErrorDetails.Message
                }

            } 
            catch 
            {
                $msg = $_.ErrorDetails.Message
            }
        }
        
        throw "OpenAI: $msg"
    }

    Get-ResponseOutputText -Resp $resp
}

function New-DashboardFromReportJson {
    param(
        [string]$ReportDir = $script:ReportDir,
        [string]$KeyPath = $script:KeyPath,
        [string]$Model = 'gpt-5.2',
        [int]$Depth = 30,
        [int]$MaxOutputTokens = 1000000,
        [int]$MaxPromptChars = 900000,
        [switch]$Open
    )

    # Checks the report directory and falls back to the `files` subfolder if JSON reports are not found in the main directory.
    if ((Test-Path -LiteralPath $ReportDir) -and
        -not (Get-ChildItem -LiteralPath $ReportDir -File -Filter '*.json' -ErrorAction SilentlyContinue) -and
        (Test-Path -LiteralPath (Join-Path $ReportDir 'files')))
        {

        $maybe = Join-Path $ReportDir 'files'
        if (Get-ChildItem -LiteralPath $maybe -File -Filter '*.json' -ErrorAction SilentlyContinue) 
        {
            $ReportDir = $maybe
        }
    }

    $files = Get-ChildItem -LiteralPath $ReportDir -File -Filter '*.json' | Sort-Object Name
    if (-not $files) 
    {
        throw "В $ReportDir no *.json"
    }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("Generate a single self-contained file dashboard.html (everything inside: HTML + CSS + JS).")
    [void]$sb.AppendLine("Return ONLY pure HTML (no markdown and no ```).")
    [void]$sb.AppendLine("Create readable sections for each JSON: headers, cards/tables, basic layout.")
    [void]$sb.AppendLine()

    foreach ($f in $files)
    {
        $raw = Get-Content -LiteralPath $f.FullName -Raw
        [void]$sb.AppendLine("===== FILE: $($f.Name) =====")
        [void]$sb.AppendLine($raw)
        [void]$sb.AppendLine()
    }

    $prompt = $sb.ToString()

    $html = Invoke-OpenAIText -Text $prompt -Model $Model -Depth $Depth -MaxOutputTokens $MaxOutputTokens -KeyPath $KeyPath

    $m = [regex]::Match($html, '(?is)<!doctype html.*</html>')
    
    if ($m.Success)
    {
        $html = $m.Value
    }
    
    if ($html -notmatch '(?is)</html>\s*$') 
    {
        throw "The model did not return a complete HTML document (missing </html>).."
    }

    $outPath = Join-Path $ReportDir 'dashboard.html'
    Set-Content -LiteralPath $outPath -Value $html -Encoding UTF8

    $resolved = (Resolve-Path -LiteralPath $outPath).Path
    
    if ($Open)
    {
        Start-Process $resolved
    }
    $resolved
}
