#requires -version 5.1
$ErrorActionPreference = 'Stop'   # try/catch
Set-StrictMode -Off

# connect WinForms
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing


# URL validation
#   If https:// is missing, force-add it.
#   If the host is missing, throw an error.
#   If the string is empty, throw an error.
function Normalize-Website([string]$Website)
{
    $w = ($Website ?? '').Trim()

    if (-not $w)
    {
        throw 'Empty website address.'
    }

    if ($w -notmatch '^https?://')
    {
        $w = 'https://' + $w
    }

    try
    {
        $u = [Uri]$w
    }
    catch
    {
        throw "Invalid URL: $Website"
    }

    if (-not $u.Host)
    {
        throw "Invalid URL: $Website"
    }

    $u.AbsoluteUri
}


# Resolve script directory (file or interactive run)
$scriptDir = if ($PSScriptRoot)
{
    $PSScriptRoot
}
else
{
    Split-Path -Parent $MyInvocation.MyCommand.Path
}


$sourceRoot = Split-Path -Parent $scriptDir     # ...\api\Source
$apiRoot    = Split-Path -Parent $sourceRoot    # ...\api

$reportRoot  = Join-Path $apiRoot 'report'
$reportFiles = Join-Path $reportRoot 'files'


$psMain = Join-Path $sourceRoot 'pagespeed_google\main.ps1'
$shMain = Join-Path $sourceRoot 'SecurityHeaders\main.ps1'
$aiMain = Join-Path $sourceRoot 'ChatGPT\main.ps1'


# Validate required script files and dot-source them into current scope
foreach ($p in @($psMain, $shMain, $aiMain))
{
    if (-not (Test-Path -LiteralPath $p))
    {
        throw "File not found: $p"
    }

    . $p
}


# Working with WinForms.
# Creating a basic interface:
#   An input field
#   A button
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Reports'
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object System.Drawing.Size(520, 110)
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false

$lbl = New-Object System.Windows.Forms.Label
$lbl.Text = 'Website:'
$lbl.AutoSize = $true
$lbl.Location = New-Object System.Drawing.Point(12, 16)

$txt = New-Object System.Windows.Forms.TextBox
$txt.Location = New-Object System.Drawing.Point(80, 12)
$txt.Size = New-Object System.Drawing.Size(420, 24)
$txt.Text = 'https://google.com'

$btn = New-Object System.Windows.Forms.Button
$btn.Text = 'Start'
$btn.Location = New-Object System.Drawing.Point(12, 46)
$btn.Size = New-Object System.Drawing.Size(100, 30)

$form.Controls.AddRange(@($lbl, $txt, $btn))


# Creating a WinForms button click event
$btn.Add_Click({
    try
    {
        $btn.Enabled = $false

        # Getting a validated website address from the input field
        $website = Normalize-Website $txt.Text

        # Call the functions Run-PageSpeed (from pagespeed_google/main.ps1)
        # and Save-SecurityHeadersReport (from SecurityHeaders/main.ps1)
        $ps = Run-PageSpeed -Website $website
        $sh = Save-SecurityHeadersReport -Website $website


        $jsonDir = $null

        # Check report/files for existing JSON reports
        if (Test-Path -LiteralPath $reportFiles)
        {
            if (Get-ChildItem -LiteralPath $reportFiles -File -Filter '*.json' -ErrorAction SilentlyContinue)
            {
                $jsonDir = $reportFiles
            }
        }

        # Fallback to report if no JSON files were found in report/files
        if (-not $jsonDir -and (Test-Path -LiteralPath $reportRoot))
        {
            if (Get-ChildItem -LiteralPath $reportRoot -File -Filter '*.json' -ErrorAction SilentlyContinue)
            {
                $jsonDir = $reportRoot
            }
        }

        # Stop execution if report data is missing
        if (-not $jsonDir)
        {
            throw "No *.json files found in $reportFiles or $reportRoot"
        }


        # Show an information message box with execution results
        # and ask whether to generate dashboard.html
        $dr = [System.Windows.Forms.MessageBox]::Show(
            "Done.`n`n$($ps | Out-String)`n$($sh | Out-String)`nGenerate dashboard.html?",
            'Done',
            [System.Windows.Forms.MessageBoxButtons]::OKCancel,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )

        # If the user clicks OK, generate dashboard.html from the JSON reports
        if ($dr -eq [System.Windows.Forms.DialogResult]::OK)
        {
            New-DashboardFromReportJson -ReportDir $jsonDir -Open | Out-Null
        }
    }
    catch
    {
        [System.Windows.Forms.MessageBox]::Show(
            $_.Exception.Message,
            'Error',
            'OK',
            'Error'
        ) | Out-Null
    }
    finally
    {
        $btn.Enabled = $true
    }
})


# Open the WinForms window as a modal dialog
# and block script execution until it is closed
[void]$form.ShowDialog()
