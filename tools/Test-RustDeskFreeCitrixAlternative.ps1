[CmdletBinding()]
param()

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

$projectRoot = Split-Path -Parent $PSScriptRoot
$scriptPath = Join-Path $projectRoot 'Invoke-CitrixFreeLearningPlan.ps1'
$proofPath = Join-Path $projectRoot 'RustDeskFree-Citrix-Alternative-Proof.json'

Assert-True ($PSVersionTable.PSVersion.Major -eq 5) "Expected Windows PowerShell 5.x, got $($PSVersionTable.PSVersion)."
Assert-True (Test-Path -LiteralPath $scriptPath) "Missing main script: $scriptPath"

$scriptText = Get-Content -LiteralPath $scriptPath -Raw
$null = [scriptblock]::Create($scriptText)

& $scriptPath -OutputDirectory $projectRoot
Assert-True (Test-Path -LiteralPath $proofPath) "Missing generated proof file: $proofPath"

$proof = Get-Content -LiteralPath $proofPath -Raw | ConvertFrom-Json
Assert-True ($proof.status -eq 'PASS') "Proof status was not PASS."
Assert-True ($proof.tool -eq 'RustDesk') "Proof tool was not RustDesk."
Assert-True ($proof.accountRequired -eq $false) 'Proof unexpectedly says an account is required.'
Assert-True ($proof.adminRequired -eq $false) 'Proof unexpectedly says admin is required.'
Assert-True (Test-Path -LiteralPath $proof.installPath) "Installed executable missing: $($proof.installPath)"

$process = Get-Process -Name 'RustDesk' -ErrorAction SilentlyContinue | Select-Object -First 1
Assert-True ($null -ne $process) 'RustDesk process is not running.'

Write-Host 'PASS: Study-packaged RustDesk automation verified in Windows PowerShell 5.'
Write-Host "Project: $projectRoot"
Write-Host "Script:  $scriptPath"
Write-Host "Proof:   $proofPath"
Write-Host "PID:     $($process.Id)"
