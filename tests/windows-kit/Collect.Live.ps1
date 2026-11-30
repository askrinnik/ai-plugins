<#
.SYNOPSIS
	Live smoke test of Collect-Inventory.ps1 on this computer. Exits with 1 when a check fails.

.DESCRIPTION
	Runs the real collection (read-only, one to three minutes) into a new folder under %TEMP%\windows-kit-tests\,
	checks that every raw file exists and parses, and deletes the folder. The raw data of this computer is never
	written into the repository. Test-WindowsKit.ps1 runs this file only with -Live.

.EXAMPLE
	pwsh -NoProfile -File tests/windows-kit/Collect.Live.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$scripts = Join-Path $PSScriptRoot '..' '..' 'plugins' 'windows-kit' 'skills' 'software-inventory' 'scripts'
$inv = Join-Path ([IO.Path]::GetTempPath()) 'windows-kit-tests' ("live-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$date = '2000.01.01'

$failures = 0
function Assert-Case {
	param([string]$Name, [bool]$Condition)
	if ($Condition) { Write-Host "PASS  $Name" }
	else { Write-Host "FAIL  $Name"; $script:failures++ }
}

try {
	& pwsh -NoProfile -File (Join-Path $scripts 'Initialize-Inventory.ps1') -InventoryDir $inv -Language en | Out-Null
	$out = & pwsh -NoProfile -File (Join-Path $scripts 'Collect-Inventory.ps1') -InventoryDir $inv -Date $date 2>&1
	Assert-Case 'collect: the script succeeds' ($LASTEXITCODE -eq 0)
	$raw = Join-Path $inv $date 'raw'

	$registry = @(Import-Csv (Join-Path $raw 'registry.csv'))
	Assert-Case 'collect: registry.csv has programs' ($registry.Count -gt 0 -and $registry[0].PSObject.Properties.Name -contains 'UninstallString')
	Assert-Case 'collect: shortcuts.csv exists' (Test-Path (Join-Path $raw 'shortcuts.csv'))
	Assert-Case 'collect: appx.csv exists' (Test-Path (Join-Path $raw 'appx.csv'))
	Assert-Case 'collect: browser-extensions.csv exists' (Test-Path (Join-Path $raw 'browser-extensions.csv'))
	Assert-Case 'collect: portable-folders.csv exists' (Test-Path (Join-Path $raw 'portable-folders.csv'))
	$dev = Get-Content (Join-Path $raw 'dev-tools.json') -Raw | ConvertFrom-Json
	Assert-Case 'collect: dev-tools.json parses' ($null -ne $dev)
	if ($dev.node) { Assert-Case 'collect: node version is a full version' ($dev.node -match '^v\d+\.\d+') }
	if (Get-Command winget -ErrorAction SilentlyContinue) {
		$export = Get-Content (Join-Path $raw 'winget-export.json') -Raw | ConvertFrom-Json
		Assert-Case 'collect: winget-export.json has packages' (@($export.Sources.Packages).Count -gt 0)
		$list = @(Import-Csv (Join-Path $raw 'winget-list.csv'))
		Assert-Case 'collect: winget-list.csv is parsed into Name and Id' ($list.Count -gt 0 -and ($list | Where-Object { $_.Id -and $_.Name }).Count -eq $list.Count)
	}
	if (Get-Command code -ErrorAction SilentlyContinue) {
		Assert-Case 'collect: vscode-extensions.txt lists id@version' (@(Get-Content (Join-Path $raw 'vscode-extensions.txt') | Where-Object { $_ -notmatch '^[\w.-]+@\S+$' }).Count -eq 0)
	}

	$u = & pwsh -NoProfile -File (Join-Path $scripts 'Update-Snapshot.ps1') -InventoryDir $inv -Date $date 2>&1
	Assert-Case 'update: succeeds on live data' ($LASTEXITCODE -eq 0 -and (Test-Path (Join-Path $inv $date 'changes.md')))
}
finally {
	if (Test-Path $inv) { Remove-Item $inv -Recurse -Force }
}

if ($failures) { Write-Host "$failures check(s) failed."; exit 1 }
Write-Host 'All live checks passed.'
