[CmdletBinding()]
param(
    [string]$OutputDirectory,
    [switch]$NoLaunch
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Assert-True {
    param(
        [bool]$Condition,
        [string]$Message
    )
    if (-not $Condition) {
        throw $Message
    }
}

function Invoke-HttpText {
    param(
        [string]$Name,
        [string]$Url,
        [string[]]$Needles
    )

    Write-Host "Checking: $Name"
    $response = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 45 -MaximumRedirection 5 -Headers @{
        'User-Agent' = 'Mozilla/5.0 RustDeskAutoSetup/1.0'
    }
    Assert-True ($response.StatusCode -ge 200 -and $response.StatusCode -lt 300) "Unexpected HTTP status for $Name`: $($response.StatusCode)"

    $content = [string]$response.Content
    foreach ($needle in $Needles) {
        Assert-True ($content.IndexOf($needle, [StringComparison]::OrdinalIgnoreCase) -ge 0) "Missing expected proof text for $Name`: $needle"
    }

    return [pscustomobject]@{
        Name = $Name
        Url = $Url
        StatusCode = [int]$response.StatusCode
        VerifiedText = ($Needles -join '; ')
    }
}

function Invoke-HttpJson {
    param(
        [string]$Name,
        [string]$Url
    )

    Write-Host "Checking: $Name"
    $response = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 45 -MaximumRedirection 5 -Headers @{
        'Accept' = 'application/vnd.github+json'
        'User-Agent' = 'Mozilla/5.0 RustDeskAutoSetup/1.0'
    }
    Assert-True ($response.StatusCode -ge 200 -and $response.StatusCode -lt 300) "Unexpected HTTP status for $Name`: $($response.StatusCode)"
    return ($response.Content | ConvertFrom-Json)
}

function Get-FileSha256 {
    param([string]$Path)
    return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToLowerInvariant()
}

Assert-True ($PSVersionTable.PSVersion.Major -eq 5) "Run this with Windows PowerShell 5.x. Current version: $($PSVersionTable.PSVersion)"

if ([Net.ServicePointManager]::SecurityProtocol.ToString().IndexOf('Tls12') -lt 0) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}

$scriptDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $OutputDirectory = $scriptDirectory
}
$resolvedOutput = [IO.Path]::GetFullPath($OutputDirectory)
if (-not (Test-Path -LiteralPath $resolvedOutput)) {
    New-Item -ItemType Directory -Path $resolvedOutput | Out-Null
}

$installRoot = Join-Path $env:LOCALAPPDATA 'Programs\RustDeskFreeCitrixAlternative'
$exePath = Join-Path $installRoot 'RustDesk.exe'
$metaPath = Join-Path $installRoot 'install-metadata.json'
$downloadPath = Join-Path $env:TEMP 'rd-latest-x86_64.exe'
if (-not (Test-Path -LiteralPath $installRoot)) {
    New-Item -ItemType Directory -Path $installRoot | Out-Null
}

$sources = @()
$sources += Invoke-HttpText -Name 'RustDesk official site' `
    -Url 'https://rustdesk.com/' `
    -Needles @('Open-Source Remote Access', 'remote desktop')
$sources += Invoke-HttpText -Name 'RustDesk official client docs' `
    -Url 'https://rustdesk.com/docs/en/client/' `
    -Needles @('Microsoft Windows', 'Download the exe from GitHub', '--silent-install')
$sources += Invoke-HttpText -Name 'RustDesk GitHub repository' `
    -Url 'https://github.com/rustdesk/rustdesk' `
    -Needles @('open-source remote desktop', 'Works out of the box with no configuration required')

$release = Invoke-HttpJson -Name 'RustDesk latest GitHub release' `
    -Url 'https://api.github.com/repos/rustdesk/rustdesk/releases/latest'
Assert-True ($null -ne $release.tag_name) 'GitHub release did not include tag_name.'

$asset = $release.assets |
    Where-Object { $_.name -match '^rustdesk-.+-x86_64\.exe$' } |
    Select-Object -First 1
Assert-True ($null -ne $asset) 'Could not find a Windows x86_64 RustDesk exe asset in the latest GitHub release.'
Assert-True ($asset.browser_download_url -like 'https://github.com/rustdesk/rustdesk/releases/download/*') "Unexpected download URL: $($asset.browser_download_url)"

$installedVersion = $null
$installedSha256 = $null
if (Test-Path -LiteralPath $metaPath) {
    try {
        $metadata = Get-Content -LiteralPath $metaPath -Raw | ConvertFrom-Json
        $installedVersion = [string]$metadata.version
        $installedSha256 = [string]$metadata.sha256
    } catch {
        $installedVersion = $null
        $installedSha256 = $null
    }
}

$mustDownload = $true
if ((Test-Path -LiteralPath $exePath) -and $installedVersion -eq [string]$release.tag_name) {
    $currentSha = Get-FileSha256 -Path $exePath
    if ($currentSha -eq $installedSha256) {
        $mustDownload = $false
    }
}

if ($mustDownload) {
    Write-Host "Downloading RustDesk $($release.tag_name)..."
    if (Test-Path -LiteralPath $downloadPath) {
        Remove-Item -LiteralPath $downloadPath -Force
    }
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $downloadPath -UseBasicParsing -TimeoutSec 180 -MaximumRedirection 5 -Headers @{
        'User-Agent' = 'Mozilla/5.0 RustDeskAutoSetup/1.0'
    }
    Assert-True (Test-Path -LiteralPath $downloadPath) 'RustDesk download file was not created.'
    Assert-True ((Get-Item -LiteralPath $downloadPath).Length -gt 10000000) 'RustDesk download is unexpectedly small.'

    Copy-Item -LiteralPath $downloadPath -Destination $exePath -Force
    $installedSha256 = Get-FileSha256 -Path $exePath
    $installedVersion = [string]$release.tag_name
}

Assert-True (Test-Path -LiteralPath $exePath) "Installed RustDesk executable missing: $exePath"
$exeItem = Get-Item -LiteralPath $exePath
Assert-True ($exeItem.Length -gt 10000000) "Installed RustDesk executable is unexpectedly small: $($exeItem.Length)"

$metadataOut = [pscustomobject]@{
    tool = 'RustDesk'
    purpose = 'Free no-account Citrix-like remote access practice for NOC engineering'
    version = $installedVersion
    asset = $asset.name
    source = $asset.browser_download_url
    installPath = $exePath
    sha256 = $installedSha256
    installedAt = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ssK')
    accountRequired = $false
    adminRequired = $false
}
$metadataOut | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $metaPath -Encoding UTF8

$process = Get-Process -Name 'RustDesk' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $NoLaunch) {
    if ($null -eq $process) {
        Write-Host 'Launching RustDesk...'
        $started = Start-Process -FilePath $exePath -WorkingDirectory $installRoot -PassThru
        Start-Sleep -Seconds 5
        $process = Get-Process -Name 'RustDesk' -ErrorAction SilentlyContinue |
            Where-Object { $_.Id -eq $started.Id -or $_.Path -eq $exePath } |
            Select-Object -First 1
        if ($null -eq $process) {
            $process = Get-Process -Name 'RustDesk' -ErrorAction SilentlyContinue | Select-Object -First 1
        }
    } else {
        Write-Host "RustDesk already running: PID $($process.Id)"
    }
}

Assert-True ($null -ne $process) 'RustDesk is not running after launch attempt.'

$learningPlan = @'
RustDesk is ready. Use it like a NOC remote-support tool: note your device ID and one-time access code, connect to another lab PC or VM, practice attended support, file transfer, reconnects, permissions, unattended access settings, and explaining every action as if supporting a user.
'@.Trim()

$reportPath = Join-Path $resolvedOutput 'RustDeskFree-Citrix-Alternative-Ready.md'
$proofPath = Join-Path $resolvedOutput 'RustDeskFree-Citrix-Alternative-Proof.json'
$stamp = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ssK')

$report = @"
# RustDesk Free Citrix Alternative Ready

Status: PASS
Tool: RustDesk
Installed path: $exePath
Version: $installedVersion
Running PID: $($process.Id)
Account required: No
Admin required by this setup: No

## Why This Tool

RustDesk is free, open-source remote desktop software that works out of the box with no account creation. It is close enough to Citrix-style remote access/support workflows for NOC practice: connect, authenticate, observe/control remote desktops, transfer files, and troubleshoot user sessions.

## Practice Plan

$learningPlan

## Verified Sources

$($sources | ForEach-Object { "- [$($_.Name)]($($_.Url)) - verified: $($_.VerifiedText)" } | Out-String)

- [RustDesk latest GitHub release]($($release.html_url)) - verified asset: $($asset.name)

Generated: $stamp
Runtime: Windows PowerShell $($PSVersionTable.PSVersion)
"@
$report | Set-Content -LiteralPath $reportPath -Encoding UTF8

$proof = [pscustomobject]@{
    status = 'PASS'
    generated = $stamp
    runtime = "Windows PowerShell $($PSVersionTable.PSVersion)"
    tool = 'RustDesk'
    version = $installedVersion
    asset = $asset.name
    source = $asset.browser_download_url
    installPath = $exePath
    sha256 = $installedSha256
    processId = $process.Id
    processPath = $process.Path
    accountRequired = $false
    adminRequired = $false
    report = $reportPath
    metadata = $metaPath
    sources = $sources
    practicePlan = $learningPlan
}
$proof | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $proofPath -Encoding UTF8

Write-Host ''
Write-Host 'PASS: RustDesk installed, launched, and verified automatically.'
Write-Host "Tool:   RustDesk $installedVersion"
Write-Host "Path:   $exePath"
Write-Host "PID:    $($process.Id)"
Write-Host "Report: $reportPath"
Write-Host "Proof:  $proofPath"
Write-Host ''
Write-Host $learningPlan
