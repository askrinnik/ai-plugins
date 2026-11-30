<#
.SYNOPSIS
	Creates or updates an inventory folder: software-inventory.json, rules\ and .gitignore.

.DESCRIPTION
	Writes only inside InventoryDir. Existing rules files and other files are kept.
	The settings file is written again with the given values.

	  software-inventory.json      { language, portableDirs }
	  rules\winget-exclude.txt     winget IDs that never go into install-winget.json (this computer)
	  rules\winget-undetected.txt  winget IDs kept in install-winget.json although winget export misses them
	  .gitignore                   keeps */raw/ out of git (raw data holds user names and private paths)

.PARAMETER InventoryDir
	Inventory folder. Created when it does not exist.

.PARAMETER Language
	Language of the lists: an ISO 639-1 code (en, ru, ...). changes.md has texts for en and ru; other codes get en.

.PARAMETER PortableDirs
	Folders that hold portable programs (copied, not installed), as several values or one comma-separated string.
	May be empty.

.EXAMPLE
	pwsh -NoProfile -File Initialize-Inventory.ps1 -InventoryDir D:\Inventory -Language en -PortableDirs D:\Apps
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$InventoryDir,
	[string]$Language = 'en',
	[string[]]$PortableDirs = @()
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

New-Item -ItemType Directory -Force -Path (Join-Path $InventoryDir 'rules') | Out-Null

$settings = [ordered]@{
	language     = $Language
	# pwsh -File passes "a,b" as one string: split it.
	portableDirs = @($PortableDirs | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().TrimEnd('\') } | Where-Object { $_ })
}
$settings | ConvertTo-Json | Out-File (Join-Path $InventoryDir 'software-inventory.json') -Encoding utf8
Write-Host 'Written: software-inventory.json'

$files = [ordered]@{
	'rules\winget-exclude.txt'    = @(
		'# winget IDs of this computer that never go into install-winget.json.'
		'# One ID per line; * is a wildcard; text after # is a comment.'
		'# The plugin adds its own defaults (drivers, runtimes, Windows built-ins).'
		''
	)
	'rules\winget-undetected.txt' = @(
		'# winget IDs that stay in install-winget.json on purpose, although "winget export"'
		'# does not report them. They are not reported as missing.'
		'# One ID per line; text after # is a comment.'
		''
	)
	'.gitignore'                  = @(
		'# Raw data holds user names and private paths.'
		'/*/raw/'
	)
}
foreach ($name in $files.Keys) {
	$path = Join-Path $InventoryDir $name
	if (Test-Path $path) { Write-Host "Kept: $name"; continue }
	$files[$name] | Out-File $path -Encoding utf8
	Write-Host "Written: $name"
}
