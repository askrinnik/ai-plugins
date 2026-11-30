<#
.SYNOPSIS
	Test cases of Initialize-Inventory.ps1 and Update-Snapshot.ps1 on the fictional raw data in materials\.
	Exits with 1 when a case fails.

.DESCRIPTION
	The cases read no data of this computer and start no model session. Each case works in a new folder under
	%TEMP%\windows-kit-tests\ and deletes it at the end.

	materials\snapshot-1  first snapshot: raw data and the lists that a user kept (README.md, portable.md,
	                      install-winget.json, an old changes.md)
	materials\snapshot-2  raw data of a later snapshot: Delta Player removed; Epsilon CLI, a portable NewTool,
	                      a Store app, a VS Code extension, a VS workload, a browser extension, an npm package
	                      and a WSL distribution added; several version updates

.EXAMPLE
	pwsh -NoProfile -File tests/windows-kit/Snapshot.Cases.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$scripts = Join-Path $PSScriptRoot '..' '..' 'plugins' 'windows-kit' 'skills' 'software-inventory' 'scripts'
$init = Join-Path $scripts 'Initialize-Inventory.ps1'
$update = Join-Path $scripts 'Update-Snapshot.ps1'
$materials = Join-Path $PSScriptRoot 'materials'
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) 'windows-kit-tests'

$failures = 0
function Assert-Case {
	param([string]$Name, [bool]$Condition)
	if ($Condition) { Write-Host "PASS  $Name" }
	else { Write-Host "FAIL  $Name"; $script:failures++ }
}
function Invoke-Script {
	param([string]$Script, [string[]]$Arguments)
	$out = & pwsh -NoProfile -File $Script @Arguments 2>&1
	return [pscustomobject]@{ Exit = $LASTEXITCODE; Text = ($out -join "`n") }
}
function New-Inventory {
	param([string]$Language = 'en', [string[]]$Rules = @(), [string[]]$Undetected = @())
	$dir = Join-Path $tempRoot ([guid]::NewGuid().ToString('N').Substring(0, 8))
	$r = Invoke-Script $init @('-InventoryDir', $dir, '-Language', $Language, '-PortableDirs', 'C:\Tools')
	if ($r.Exit -ne 0) { throw "init failed: $($r.Text)" }
	if ($Rules) { Add-Content (Join-Path $dir 'rules\winget-exclude.txt') $Rules }
	if ($Undetected) { Add-Content (Join-Path $dir 'rules\winget-undetected.txt') $Undetected }
	return $dir
}
function Copy-Snapshot {
	param([string]$Inventory, [string]$Material, [string]$Date, [switch]$RawOnly)
	$dst = Join-Path $Inventory $Date
	New-Item -ItemType Directory -Force $dst | Out-Null
	if ($RawOnly) { Copy-Item (Join-Path $materials $Material 'raw') $dst -Recurse }
	else { Copy-Item (Join-Path $materials $Material '*') $dst -Recurse }
}
function Get-ListIds {
	param([string]$File)
	@((Get-Content $File -Raw | ConvertFrom-Json).Sources | ForEach-Object { $_.Packages.PackageIdentifier })
}
function Get-Section {
	# Text of changes.md from "## <Title>" to the next "## ".
	param([string]$Text, [string]$Title)
	$i = $Text.IndexOf("## $Title")
	if ($i -lt 0) { return '' }
	$j = $Text.IndexOf("`n## ", $i + 3)
	if ($j -lt 0) { $j = $Text.Length }
	return $Text.Substring($i, $j - $i)
}

try {
	# --- Initialize-Inventory.ps1 --------------------------------------------------
	$inv = New-Inventory -Language 'ru'
	$s = Get-Content (Join-Path $inv 'software-inventory.json') -Raw | ConvertFrom-Json
	Assert-Case 'init: settings hold the language and the portable folder' ($s.language -eq 'ru' -and @($s.portableDirs) -contains 'C:\Tools')
	Assert-Case 'init: rules files and .gitignore exist' ((Test-Path (Join-Path $inv 'rules\winget-exclude.txt')) -and (Test-Path (Join-Path $inv 'rules\winget-undetected.txt')) -and (Test-Path (Join-Path $inv '.gitignore')))
	Assert-Case 'init: .gitignore keeps raw folders out of git' ((Get-Content (Join-Path $inv '.gitignore') -Raw) -match '/\*/raw/')
	Add-Content (Join-Path $inv 'rules\winget-exclude.txt') 'My.Package'
	$r = Invoke-Script $init @('-InventoryDir', $inv, '-Language', 'en', '-PortableDirs', 'C:\Tools,D:\Apps\')
	$s = Get-Content (Join-Path $inv 'software-inventory.json') -Raw | ConvertFrom-Json
	Assert-Case 'init again: settings are updated, trailing backslash removed' ($r.Exit -eq 0 -and $s.language -eq 'en' -and @($s.portableDirs) -contains 'D:\Apps')
	Assert-Case 'init again: existing rules are kept' ((Get-Content (Join-Path $inv 'rules\winget-exclude.txt') -Raw) -match 'My\.Package')
	Remove-Item $inv -Recurse -Force

	# --- Update-Snapshot.ps1 without raw data ----------------------------------------
	$inv = New-Inventory
	$r = Invoke-Script $update @('-InventoryDir', $inv, '-Date', '2026.01.10')
	Assert-Case 'update: fails when the snapshot has no raw folder' ($r.Exit -ne 0 -and $r.Text -match 'Collect-Inventory')
	Remove-Item $inv -Recurse -Force

	# --- First snapshot ----------------------------------------------------------------
	$inv = New-Inventory -Rules 'Fabrikam.Chat'
	Copy-Snapshot $inv 'snapshot-1' '2026.01.10' -RawOnly
	$r = Invoke-Script $update @('-InventoryDir', $inv, '-Date', '2026.01.10')
	$snap = Join-Path $inv '2026.01.10'
	$ids = Get-ListIds (Join-Path $snap 'install-winget.json')
	$changes = Get-Content (Join-Path $snap 'changes.md') -Raw
	Assert-Case 'first: the script succeeds' ($r.Exit -eq 0)
	Assert-Case 'first: winget packages are added to install-winget.json' ($ids -contains 'Alpha.Editor' -and $ids -contains 'Delta.Player')
	Assert-Case 'first: a program with its uninstaller in a portable folder is skipped' ($ids -notcontains 'Beta.Notes' -and $changes -match 'portable folder[^\n]*\r?\n\r?\n- Beta\.Notes')
	Assert-Case 'first: "Kit" is not matched to the portable shortcut "KitBackup"' ($ids -contains 'Kit.Kit')
	Assert-Case 'first: a default exclusion (runtime) is skipped' ($ids -notcontains 'Microsoft.VCRedist.2015+.x64')
	Assert-Case 'first: an exclusion of the computer rules is skipped' ($ids -notcontains 'Fabrikam.Chat' -and $changes -match '- Fabrikam\.Chat')
	Assert-Case 'first: changes.md says that it is the first snapshot' ($changes -match 'First snapshot')
	Assert-Case 'first: vscode-extensions.txt and the .vsconfig file are written' ((Test-Path (Join-Path $snap 'vscode-extensions.txt')) -and (Test-Path (Join-Path $snap 'contoso-studio-2026.vsconfig')))
	Remove-Item $inv -Recurse -Force

	# --- Environment variable in a portable folder ------------------------------------
	$env:WK_TEST_TOOLS = 'C:\Tools'
	$inv = New-Inventory
	$r = Invoke-Script $init @('-InventoryDir', $inv, '-PortableDirs', '%WK_TEST_TOOLS%')
	Copy-Snapshot $inv 'snapshot-1' '2026.01.10' -RawOnly
	$r = Invoke-Script $update @('-InventoryDir', $inv, '-Date', '2026.01.10')
	$ids = Get-ListIds (Join-Path $inv '2026.01.10\install-winget.json')
	Assert-Case 'env: settings keep the variable, the script expands it' ((Get-Content (Join-Path $inv 'software-inventory.json') -Raw) -match '%WK_TEST_TOOLS%' -and $ids -notcontains 'Beta.Notes')
	Remove-Item Env:WK_TEST_TOOLS
	Remove-Item $inv -Recurse -Force

	# --- Second snapshot ---------------------------------------------------------------
	$inv = New-Inventory -Undetected 'Manual.Tool'
	Copy-Snapshot $inv 'snapshot-1' '2026.01.10'
	Copy-Snapshot $inv 'snapshot-2' '2026.02.20' -RawOnly
	$r = Invoke-Script $update @('-InventoryDir', $inv, '-Date', '2026.02.20')
	$snap = Join-Path $inv '2026.02.20'
	$ids = Get-ListIds (Join-Path $snap 'install-winget.json')
	$changes = Get-Content (Join-Path $snap 'changes.md') -Raw
	Assert-Case 'second: the script succeeds' ($r.Exit -eq 0)
	Assert-Case 'second: the curated lists are copied, the old changes.md is not' ((Get-Content (Join-Path $snap 'README.md') -Raw) -match 'Curated list of snapshot 1' -and (Test-Path (Join-Path $snap 'portable.md')) -and $changes -notmatch 'Old run record')
	Assert-Case 'second: changes.md names the previous snapshot' ($changes -match 'Compared with snapshot `2026\.01\.10`')
	Assert-Case 'second: the new package is added, the curated ones are kept' ($ids -contains 'Epsilon.Cli' -and $ids -contains 'Manual.Tool' -and $ids -contains 'Old.Gone')
	Assert-Case 'second: a package found by a cut winget name and a portable shortcut is skipped' ($ids -notcontains 'NewTool.Edit')
	$missing = Get-Section $changes 'install-winget.json'
	Assert-Case 'second: removed packages are reported as missing' ($missing -match '- Delta\.Player' -and $missing -match '- Old\.Gone')
	Assert-Case 'second: an undetected package is not reported as missing' ($missing -notmatch 'Manual\.Tool')
	$programs = Get-Section $changes 'Programs (registry)'
	Assert-Case 'second: programs: new and gone, versions ignored' ($programs -match 'New\*\* \(1\):\s+- Epsilon CLI' -and $programs -match 'Gone\*\* \(2\):\s+- Delta Player\s+- Visual C\+\+ Redistributable\s' -and $programs -notmatch 'Alpha')
	Assert-Case 'second: programs: system components are not listed' ($programs -notmatch 'Gamma')
	Assert-Case 'second: Store app is new' ((Get-Section $changes 'Store apps') -match '- Fabrikam\.Paint')
	Assert-Case 'second: portable folder is new' ((Get-Section $changes 'Portable folders') -match 'NewTool')
	$vscode = Get-Section $changes 'VS Code extensions'
	Assert-Case 'second: VS Code: new extension, version update ignored' ($vscode -match '- contoso\.format' -and $vscode -notmatch 'contoso\.lint')
	Assert-Case 'second: Visual Studio workload is new' ((Get-Section $changes 'Visual Studio workloads') -match 'contoso-studio-2026: Contoso\.Workload\.Desktop')
	Assert-Case 'second: VS extension update is not a change' ((Get-Section $changes 'Visual Studio extensions') -match 'No changes')
	Assert-Case 'second: browser extension is new' ((Get-Section $changes 'Browser extensions') -match 'Edge: Tab Sorter')
	$dev = Get-Section $changes 'Development tools'
	Assert-Case 'second: dev tools: new npm package and WSL distribution, npm update ignored' ($dev -match 'npmGlobal: @contoso/cli' -and $dev -match 'wslDistros: Ubuntu' -and $dev -notmatch 'typescript')

	# Second run on the same day: the user's edits stay, nothing is added twice.
	Set-Content (Join-Path $snap 'README.md') 'Edited by the user.'
	$r = Invoke-Script $update @('-InventoryDir', $inv, '-Date', '2026.02.20')
	$ids2 = Get-ListIds (Join-Path $snap 'install-winget.json')
	Assert-Case 'rerun: the edited list is kept' ((Get-Content (Join-Path $snap 'README.md') -Raw) -match 'Edited by the user')
	Assert-Case 'rerun: no package is added twice' ($ids2.Count -eq $ids.Count -and @($ids2 | Sort-Object -Unique).Count -eq $ids2.Count)

	# A new exclusion removes a listed package.
	Add-Content (Join-Path $inv 'rules\winget-exclude.txt') 'Alpha.*    # not needed any more'
	$r = Invoke-Script $update @('-InventoryDir', $inv, '-Date', '2026.02.20')
	$ids3 = Get-ListIds (Join-Path $snap 'install-winget.json')
	$changes = Get-Content (Join-Path $snap 'changes.md') -Raw
	Assert-Case 'rules: a wildcard exclusion removes the listed package' ($ids3 -notcontains 'Alpha.Editor' -and $changes -match 'excluded by rules[^\n]*\r?\n\r?\n- Alpha\.Editor')
	Remove-Item $inv -Recurse -Force

	# --- Language ------------------------------------------------------------------------
	$inv = New-Inventory -Language 'ru'
	Copy-Snapshot $inv 'snapshot-1' '2026.01.10' -RawOnly
	$r = Invoke-Script $update @('-InventoryDir', $inv, '-Date', '2026.01.10')
	Assert-Case 'language: changes.md is written in Russian' ((Get-Content (Join-Path $inv '2026.01.10\changes.md') -Raw) -match 'Первый снимок')
	Remove-Item $inv -Recurse -Force
}
finally {
	if ((Test-Path $tempRoot) -and -not (Get-ChildItem $tempRoot)) { Remove-Item $tempRoot -Force }
}

if ($failures) { Write-Host "$failures case(s) failed."; exit 1 }
Write-Host 'All snapshot cases passed.'
