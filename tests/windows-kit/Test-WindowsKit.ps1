<#
.SYNOPSIS
	Runs every test case file of windows-kit (*.Cases.ps1 in this folder) and exits with 1 when any of them fails.

.DESCRIPTION
	The cases use the fictional raw data in materials\, read no data of this computer and start no model session.
	With -Live, the runner also runs Collect.Live.ps1: the real collection on this computer, into %TEMP%.

.EXAMPLE
	pwsh -NoProfile -File tests/windows-kit/Test-WindowsKit.ps1

.EXAMPLE
	pwsh -NoProfile -File tests/windows-kit/Test-WindowsKit.ps1 -Live
#>
[CmdletBinding()]
param([switch]$Live)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$files = @(Get-ChildItem -Path $PSScriptRoot -Filter '*.Cases.ps1' | Sort-Object Name)
if ($Live) { $files += Get-Item (Join-Path $PSScriptRoot 'Collect.Live.ps1') }

$failed = [System.Collections.Generic.List[string]]::new()
foreach ($file in $files) {
	Write-Host "=== $($file.Name)"
	& pwsh -NoProfile -File $file.FullName
	if ($LASTEXITCODE -ne 0) { $failed.Add($file.Name) }
	Write-Host ''
}

if ($failed.Count) {
	Write-Host "Failed: $($failed -join ', ')"
	exit 1
}
Write-Host 'All windows-kit test files passed.'
