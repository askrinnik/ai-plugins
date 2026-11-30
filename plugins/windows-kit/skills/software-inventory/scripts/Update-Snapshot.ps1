<#
.SYNOPSIS
	Prepares a snapshot folder after Collect-Inventory.ps1: copies the curated lists of the previous snapshot,
	writes the generated files, drafts install-winget.json and writes changes.md.

.DESCRIPTION
	Reads only <InventoryDir>; changes nothing outside <InventoryDir>\<Date>.

	1. Curated files (*.md except changes.md, install-winget.json) of the previous snapshot are copied into the
	   snapshot folder when the folder does not have them yet. A second run on the same day keeps the edits.
	2. Generated files are written again on every run: vscode-extensions.txt, <product>.vsconfig.
	3. install-winget.json: the current list (or the copied one) plus the packages of "winget export" that are new,
	   minus the IDs that match the exclusion rules, minus the packages whose program lives in a portable folder.
	4. changes.md: the draft decisions and what appeared and disappeared since the previous snapshot.

	Exclusion rules: <skill>\defaults\winget-exclude.txt and <InventoryDir>\rules\winget-exclude.txt.
	IDs in <InventoryDir>\rules\winget-undetected.txt are not reported as missing.

.PARAMETER InventoryDir
	Inventory folder (holds software-inventory.json).

.PARAMETER Date
	Snapshot folder name. Default: today as yyyy.MM.dd.

.EXAMPLE
	pwsh -NoProfile -File Update-Snapshot.ps1 -InventoryDir D:\Inventory
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$InventoryDir,
	[string]$Date = (Get-Date -Format 'yyyy.MM.dd')
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$settingsFile = Join-Path $InventoryDir 'software-inventory.json'
if (-not (Test-Path $settingsFile)) { throw "No $settingsFile. Run Initialize-Inventory.ps1 first." }
$settings = Get-Content $settingsFile -Raw | ConvertFrom-Json
$portableDirs = @($settings.portableDirs | Where-Object { $_ } | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') + '\' })
$lang = if ($settings.language -eq 'ru') { 'ru' } else { 'en' }

$cur = Join-Path $InventoryDir $Date
$raw = Join-Path $cur 'raw'
if (-not (Test-Path $raw)) { throw "No $raw. Run Collect-Inventory.ps1 first." }

$prev = Get-ChildItem -LiteralPath $InventoryDir -Directory |
	Where-Object { $_.Name -match '^\d{4}\.\d{2}\.\d{2}$' -and $_.Name -lt $Date } |
	Sort-Object Name | Select-Object -Last 1
$prevRaw = if ($prev -and (Test-Path (Join-Path $prev.FullName 'raw'))) { Join-Path $prev.FullName 'raw' } else { $null }

# --- Text of changes.md ----------------------------------------------------------
$T = @{
	en = @{
		Title = 'Changes'; Since = 'Compared with snapshot'; First = 'First snapshot: there is nothing to compare with.'
		NoPrevRaw = 'The previous snapshot has no raw folder: only install-winget.json and vscode-extensions.txt are compared.'
		Copied = 'Copied from the previous snapshot'; Generated = 'Written from raw data'
		Winget = 'install-winget.json (draft)'; Added = 'Added: new winget packages'; Portable = 'Skipped: the program lives in a portable folder'
		Excluded = 'Skipped: excluded by rules'; RemovedByRule = 'Removed from the list: excluded by rules'
		Missing = 'In the list, but winget export does not report it (removed? or add it to rules\winget-undetected.txt)'
		Programs = 'Programs (registry)'; Store = 'Store apps'; PortableFolders = 'Portable folders'; VsCode = 'VS Code extensions'
		VsConfig = 'Visual Studio workloads and components'; VsExt = 'Visual Studio extensions'; Browser = 'Browser extensions'; Dev = 'Development tools'
		New = 'New'; Gone = 'Gone'; Changed = 'Changed'; None = 'No changes.'
	}
	ru = @{
		Title = 'Изменения'; Since = 'Сравнение со снимком'; First = 'Первый снимок: сравнивать не с чем.'
		NoPrevRaw = 'У прошлого снимка нет папки raw: сравниваются только install-winget.json и vscode-extensions.txt.'
		Copied = 'Скопировано из прошлого снимка'; Generated = 'Записано по сырым данным'
		Winget = 'install-winget.json (черновик)'; Added = 'Добавлено: новые пакеты winget'; Portable = 'Пропущено: программа лежит в папке портативных'
		Excluded = 'Пропущено: исключено правилами'; RemovedByRule = 'Убрано из списка: исключено правилами'
		Missing = 'Есть в списке, но winget export его не видит (удалено? или добавить в rules\winget-undetected.txt)'
		Programs = 'Программы (реестр)'; Store = 'Приложения Store'; PortableFolders = 'Папки портативных программ'; VsCode = 'Расширения VS Code'
		VsConfig = 'Нагрузки и компоненты Visual Studio'; VsExt = 'Расширения Visual Studio'; Browser = 'Расширения браузеров'; Dev = 'Инструменты разработки'
		New = 'Появилось'; Gone = 'Пропало'; Changed = 'Изменилось'; None = 'Изменений нет.'
	}
}[$lang]

$md = [System.Collections.Generic.List[string]]::new()
function Add-Line([string]$Line = '') { $md.Add($Line) }
function Add-List([string]$Title, $Items) {
	$items = @($Items | Where-Object { $_ })
	if (-not $items.Count) { return }
	Add-Line "**$Title** ($($items.Count)):"
	Add-Line
	$items | ForEach-Object { Add-Line "- $_" }
	Add-Line
}
function Add-Diff([string]$Section, $Old, $New) {
	$o = @($Old | Where-Object { $_ } | Sort-Object -Unique); $n = @($New | Where-Object { $_ } | Sort-Object -Unique)
	$added = @($n | Where-Object { $o -notcontains $_ }); $gone = @($o | Where-Object { $n -notcontains $_ })
	Add-Line "## $Section"
	Add-Line
	if (-not $added.Count -and -not $gone.Count) { Add-Line $T.None; Add-Line; return }
	Add-List $T.New $added
	Add-List $T.Gone $gone
}
function Read-Csv([string]$Dir, [string]$Name) {
	if (-not $Dir) { return @() }
	$p = Join-Path $Dir $Name
	if ((Test-Path $p) -and (Get-Item $p).Length -gt 3) { @(Import-Csv $p) } else { @() }
}
function Read-Lines([string]$Path) {
	if ($Path -and (Test-Path $Path)) { @(Get-Content $Path | ForEach-Object { ($_ -replace '#.*$', '').Trim() } | Where-Object { $_ }) } else { @() }
}
function Test-Match([string]$Id, $Patterns) { foreach ($p in $Patterns) { if ($Id -like $p) { return $true } }; return $false }

# --- 1. Curated files ------------------------------------------------------------
$copied = @()
if ($prev) {
	Get-ChildItem -LiteralPath $prev.FullName -File | Where-Object {
		($_.Extension -eq '.md' -and $_.Name -ne 'changes.md') -or $_.Name -eq 'install-winget.json'
	} | ForEach-Object {
		$dst = Join-Path $cur $_.Name
		if (-not (Test-Path $dst)) { Copy-Item -LiteralPath $_.FullName $dst; $copied += $_.Name }
	}
}

# --- 2. Generated files ----------------------------------------------------------
$generated = @()
$vsc = Join-Path $raw 'vscode-extensions.txt'
if (Test-Path $vsc) { Copy-Item $vsc (Join-Path $cur 'vscode-extensions.txt') -Force; $generated += 'vscode-extensions.txt' }
Get-ChildItem -LiteralPath $raw -Filter 'vs-*.vsconfig' | ForEach-Object {
	$name = $_.Name.Substring(3)
	Copy-Item -LiteralPath $_.FullName (Join-Path $cur $name) -Force
	$generated += $name
}

# --- 3. install-winget.json --------------------------------------------------------
$skillDir = Split-Path $PSScriptRoot -Parent
$exclude = @(Read-Lines (Join-Path $skillDir 'defaults\winget-exclude.txt')) + @(Read-Lines (Join-Path $InventoryDir 'rules\winget-exclude.txt'))
$undetected = Read-Lines (Join-Path $InventoryDir 'rules\winget-undetected.txt')

$exportFile = Join-Path $raw 'winget-export.json'
$export = if (Test-Path $exportFile) { Get-Content $exportFile -Raw | ConvertFrom-Json } else { $null }
$exportPkgs = @(foreach ($s in $export.Sources) { foreach ($p in $s.Packages) { [pscustomobject]@{ Id = $p.PackageIdentifier; Source = $s.SourceDetails } } })
$exportIds = @($exportPkgs.Id)

$listFile = Join-Path $cur 'install-winget.json'
$list = if (Test-Path $listFile) { Get-Content $listFile -Raw | ConvertFrom-Json } else {
	[pscustomobject]@{ '$schema' = 'https://aka.ms/winget-packages.schema.2.0.json'; CreationDate = ''; Sources = @() }
}
$baseIds = @(foreach ($s in $list.Sources) { $s.Packages.PackageIdentifier })

# Portable check: the winget list name of the package leads to a registry entry or a shortcut inside a portable folder.
$wingetList = Read-Csv $raw 'winget-list.csv'
$registry = Read-Csv $raw 'registry.csv'
$shortcuts = Read-Csv $raw 'shortcuts.csv'
function Test-InPortable([string]$Path) {
	if (-not $Path) { return $false }
	$p = $Path.Trim('"', ' ')
	foreach ($d in $portableDirs) { if ($p.StartsWith($d, [StringComparison]::OrdinalIgnoreCase)) { return $true } }
	return $false
}
# Names match when they are equal or when one continues the other after a space, "-" or "(":
# "Audacity" matches "Audacity 3.7.9", but "Git" does not match "GitHub Backup".
# winget list cuts long names with "…"; such a name matches any name that starts with it.
function Test-NameMatch([string]$A, [string]$B) {
	if (-not $A -or -not $B) { return $false }
	$cut = $A.EndsWith([string][char]0x2026)
	$a = $A.TrimEnd([char]0x2026).Trim(); $b = $B.Trim()
	if ($cut) { return $b.StartsWith($a, [StringComparison]::OrdinalIgnoreCase) }
	if ($a.Length -gt $b.Length) { $x = $a; $a = $b; $b = $x }
	if (-not $b.StartsWith($a, [StringComparison]::OrdinalIgnoreCase)) { return $false }
	return $b.Length -eq $a.Length -or (' -(').Contains($b[$a.Length])
}
function Test-PortablePackage([string]$Id) {
	foreach ($row in ($wingetList | Where-Object Id -eq $Id)) {
		foreach ($r in $registry) {
			if ((Test-NameMatch $row.Name $r.Name) -and ((Test-InPortable $r.InstallLocation) -or (Test-InPortable $r.DisplayIcon) -or (Test-InPortable $r.UninstallString))) { return $true }
		}
		foreach ($s in $shortcuts) {
			if ((Test-NameMatch $row.Name $s.Name) -and (Test-InPortable $s.Target)) { return $true }
		}
	}
	return $false
}

$added = @(); $skipPortable = @(); $skipExcluded = @()
foreach ($p in $exportPkgs) {
	if ($baseIds -contains $p.Id) { continue }
	if (Test-Match $p.Id $exclude) { $skipExcluded += $p.Id; continue }
	if (Test-PortablePackage $p.Id) { $skipPortable += $p.Id; continue }
	$src = $list.Sources | Where-Object { $_.SourceDetails.Name -eq $p.Source.Name } | Select-Object -First 1
	if (-not $src) {
		$src = [pscustomobject]@{ Packages = @(); SourceDetails = $p.Source }
		$list.Sources = @($list.Sources) + $src
	}
	$src.Packages = @($src.Packages) + [pscustomobject]@{ PackageIdentifier = $p.Id }
	$added += $p.Id
}
$removedByRule = @()
foreach ($s in $list.Sources) {
	$keep = @($s.Packages | Where-Object { -not (Test-Match $_.PackageIdentifier $exclude) })
	$removedByRule += @($s.Packages | Where-Object { Test-Match $_.PackageIdentifier $exclude } | ForEach-Object PackageIdentifier)
	$s.Packages = $keep
}
$list.Sources = @($list.Sources | Where-Object { @($_.Packages).Count })
$missing = @()
if ($export) {
	$listed = @(foreach ($s in $list.Sources) { $s.Packages.PackageIdentifier })
	$missing = @($listed | Where-Object { $exportIds -notcontains $_ -and $undetected -notcontains $_ })
}
if ($export -or (Test-Path $listFile)) {
	$list.CreationDate = (Get-Date).ToString('o')
	$list | ConvertTo-Json -Depth 6 | Out-File $listFile -Encoding utf8
}

# --- 4. changes.md -----------------------------------------------------------------
Add-Line "# $($T.Title): $Date"
Add-Line
if ($prev) { Add-Line "$($T.Since) ``$($prev.Name)``." } else { Add-Line $T.First }
if ($prev -and -not $prevRaw) { Add-Line; Add-Line $T.NoPrevRaw }
Add-Line
Add-List $T.Copied $copied
Add-List $T.Generated $generated

Add-Line "## $($T.Winget)"
Add-Line
if (-not ($added + $skipPortable + $skipExcluded + $removedByRule + $missing).Count) { Add-Line $T.None; Add-Line }
Add-List $T.Added $added
Add-List $T.Portable $skipPortable
Add-List $T.Excluded $skipExcluded
Add-List $T.RemovedByRule $removedByRule
Add-List $T.Missing $missing

if ($prev) {
	$prevVsc = if ($prevRaw -and (Test-Path (Join-Path $prevRaw 'vscode-extensions.txt'))) { Join-Path $prevRaw 'vscode-extensions.txt' } else { Join-Path $prev.FullName 'vscode-extensions.txt' }
	$idOnly = { param($f) if (Test-Path $f) { @(Get-Content $f | Where-Object { $_ } | ForEach-Object { ($_ -split '@')[0].ToLowerInvariant() }) } else { @() } }
	Add-Diff $T.VsCode (& $idOnly $prevVsc) (& $idOnly $vsc)
}

if ($prevRaw) {
	$visible = { param($rows) $rows | Where-Object { $_.SystemComponent -ne 'True' -and $_.HasParent -ne 'True' } }
	# Compare names without version numbers, so that an update is not reported as a new program.
	$norm = { param($n) (($n -replace '\(?\bv?\d+([.\-]\d+)+\S*\)?', '' -replace '\(\s*\)', '' -replace '\s{2,}', ' ').Trim(' -')) }
	Add-Diff $T.Programs (& $visible (Read-Csv $prevRaw 'registry.csv') | ForEach-Object { & $norm $_.Name }) (& $visible $registry | ForEach-Object { & $norm $_.Name })
	Add-Diff $T.Store ((Read-Csv $prevRaw 'appx.csv') | Where-Object SignatureKind -eq 'Store' | ForEach-Object Name) ((Read-Csv $raw 'appx.csv') | Where-Object SignatureKind -eq 'Store' | ForEach-Object Name)
	Add-Diff $T.PortableFolders ((Read-Csv $prevRaw 'portable-folders.csv') | ForEach-Object { Join-Path $_.Root $_.Folder }) ((Read-Csv $raw 'portable-folders.csv') | ForEach-Object { Join-Path $_.Root $_.Folder })

	$comps = { param($dir) @(Get-ChildItem -LiteralPath $dir -Filter 'vs-*.vsconfig' -ErrorAction SilentlyContinue | ForEach-Object {
		$product = $_.BaseName.Substring(3); (Get-Content $_.FullName -Raw | ConvertFrom-Json).components | ForEach-Object { "${product}: $_" } }) }
	Add-Diff $T.VsConfig (& $comps $prevRaw) (& $comps $raw)
	Add-Diff $T.VsExt ((Read-Csv $prevRaw 'vs-extensions.csv') | ForEach-Object { "$($_.Name) ($($_.Id))" }) ((Read-Csv $raw 'vs-extensions.csv') | ForEach-Object { "$($_.Name) ($($_.Id))" })
	Add-Diff $T.Browser ((Read-Csv $prevRaw 'browser-extensions.csv') | ForEach-Object { "$($_.Browser): $($_.Name) ($($_.Id))" }) ((Read-Csv $raw 'browser-extensions.csv') | ForEach-Object { "$($_.Browser): $($_.Name) ($($_.Id))" })

	$devItems = { param($dir) $f = Join-Path $dir 'dev-tools.json'
		if (-not (Test-Path $f)) { return @() }
		$j = Get-Content $f -Raw | ConvertFrom-Json
		@(foreach ($prop in $j.PSObject.Properties) {
			# Drop the npm package version (name@1.2.3), so that an update is not reported as a new package.
			foreach ($v in @($prop.Value)) { if ($v) { "$($prop.Name): $($v -replace '(?<=.)@\d.*$', '')" } }
		}) }
	Add-Diff $T.Dev (& $devItems $prevRaw) (& $devItems $raw)
}

$md | Out-File (Join-Path $cur 'changes.md') -Encoding utf8

Write-Host "Snapshot: $cur"
Write-Host "Previous: $(if ($prev) { $prev.Name } else { '-' })"
Write-Host "Copied: $($copied -join ', ')"
Write-Host "Generated: $($generated -join ', ')"
Write-Host "install-winget.json: +$($added.Count) added, $($skipPortable.Count) portable, $($skipExcluded.Count) excluded, -$($removedByRule.Count) by rules, $($missing.Count) missing"
Write-Host 'Done.'
