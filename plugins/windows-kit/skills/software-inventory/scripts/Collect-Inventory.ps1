<#
.SYNOPSIS
	Collects a raw inventory of the installed software into <InventoryDir>\<Date>\raw.

.DESCRIPTION
	Read-only: installs nothing, changes no settings, needs no admin rights.
	The raw folder holds user names and private paths; the inventory .gitignore keeps it out of git.

	Files in raw\:
	  registry.csv            registry Uninstall keys (HKLM 64/32-bit, HKCU)
	  appx.csv                Microsoft Store / Appx packages (no frameworks, no system packages)
	  winget-list.txt/.csv    winget list (text and parsed: Name, Id, Version, Source)
	  winget-export.json      winget export (packages that winget can reinstall)
	  shortcuts.csv           shortcuts on both desktops and in both Start Menus
	  portable-folders.csv    folders in the portable folders of software-inventory.json	  vscode-extensions.txt   VS Code extensions (id@version)
	  visualstudio.json       Visual Studio / SSMS instances (vswhere)
	  vs-<slug>.vsconfig      selected workloads and components of each instance
	  vs-extensions.csv       user VSIX extensions
	  browser-extensions.csv  Chrome / Edge / Brave / Vivaldi / Firefox extensions
	  dev-tools.json          npm, Python (uv, pip --user), .NET, Rust, WSL
	  dev-tools.txt           the same, as command output

.PARAMETER InventoryDir
	Inventory folder made by Initialize-Inventory.ps1 (holds software-inventory.json).

.PARAMETER Date
	Snapshot folder name. Default: today as yyyy.MM.dd.

.EXAMPLE
	pwsh -NoProfile -File Collect-Inventory.ps1 -InventoryDir D:\Inventory
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory)][string]$InventoryDir,
	[string]$Date = (Get-Date -Format 'yyyy.MM.dd')
)

$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$settingsFile = Join-Path $InventoryDir 'software-inventory.json'
if (-not (Test-Path $settingsFile)) { throw "No $settingsFile. Run Initialize-Inventory.ps1 first." }
$settings = Get-Content $settingsFile -Raw | ConvertFrom-Json
# Folders may hold environment variables (%OneDrive%, %USERPROFILE%), so that the settings carry no user name.
$portableDirs = @($settings.portableDirs | Where-Object { $_ } | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_) })
$OutDir = Join-Path (Join-Path $InventoryDir $Date) 'raw'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Write-Host "Output: $OutDir"

function Save-Text([string]$Name, $Lines) {
	$Lines | Out-File -FilePath (Join-Path $OutDir $Name) -Encoding utf8
}
function Save-Csv([string]$Name, $Rows) {
	$path = Join-Path $OutDir $Name
	if ($Rows) { $Rows | Export-Csv $path -Encoding utf8 } else { Set-Content $path '' -Encoding utf8 }
}
function Get-Slug([string]$Text) {
	(($Text.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-'))
}
function Invoke-Tool([string]$Name, [string[]]$Arguments) {
	if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) { return $null }
	@(& $Name @Arguments 2>&1 | ForEach-Object { "$_" })
}

# --- Registry ------------------------------------------------------------------
Write-Host 'Registry...'
$roots = @(
	@{ Scope = 'HKLM64'; Path = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' },
	@{ Scope = 'HKLM32'; Path = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' },
	@{ Scope = 'HKCU'; Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' }
)
$reg = foreach ($r in $roots) {
	Get-ItemProperty $r.Path -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName } | ForEach-Object {
		[pscustomobject]@{
			Name            = $_.DisplayName.Trim()
			Version         = $_.DisplayVersion
			Publisher       = $_.Publisher
			InstallDate     = $_.InstallDate
			Scope           = $r.Scope
			SystemComponent = [bool]$_.SystemComponent
			HasParent       = [bool]$_.ParentKeyName
			InstallLocation = $_.InstallLocation
			DisplayIcon     = $_.DisplayIcon
			UninstallString = $_.UninstallString
			KeyName         = $_.PSChildName
		}
	}
}
Save-Csv 'registry.csv' ($reg | Sort-Object Name)

# --- Appx / Store --------------------------------------------------------------
Write-Host 'Appx...'
Save-Csv 'appx.csv' (Get-AppxPackage -ErrorAction SilentlyContinue |
	Where-Object { -not $_.IsFramework -and -not $_.IsResourcePackage -and $_.SignatureKind -ne 'System' } |
	Select-Object Name, Version, Publisher, SignatureKind, PackageFamilyName, NonRemovable | Sort-Object Name)

# --- winget --------------------------------------------------------------------
if (Get-Command winget -ErrorAction SilentlyContinue) {
	Write-Host 'winget...'
	$list = @(winget list --disable-interactivity 2>&1 | ForEach-Object { "$_" })
	Save-Text 'winget-list.txt' $list
	# Parse the fixed-width table: the header line has "Id" and "Version"; the next line is dashes.
	$h = 0..($list.Count - 1) | Where-Object { $list[$_] -match '\bId\b' -and $list[$_] -match '\bVersion\b' -and $list[$_ + 1] -match '^-{10,}' } | Select-Object -First 1
	$rows = @()
	if ($null -ne $h) {
		$header = $list[$h]
		$cols = [regex]::Matches($header, '\S+') | ForEach-Object { [pscustomobject]@{ Name = $_.Value; Start = $_.Index } }
		$idCol = ($cols | Where-Object Name -eq 'Id').Start
		$verCol = ($cols | Where-Object Name -eq 'Version').Start
		$srcCol = ($cols | Where-Object Name -eq 'Source').Start
		$rows = foreach ($line in $list[($h + 2)..($list.Count - 1)]) {
			if ($line.Length -le $verCol) { continue }
			[pscustomobject]@{
				Name    = $line.Substring(0, $idCol).Trim()
				Id      = $line.Substring($idCol, $verCol - $idCol).Trim()
				Version = ($line.Substring($verCol) -split '\s{2,}|\s+(?=\S+$)')[0].Trim()
				Source  = if ($srcCol -and $line.Length -gt $srcCol) { $line.Substring($srcCol).Trim() } else { '' }
			}
		}
	}
	Save-Csv 'winget-list.csv' $rows
	winget export -o (Join-Path $OutDir 'winget-export.json') --include-versions --disable-interactivity 2>&1 |
		Out-File (Join-Path $OutDir 'winget-export.log') -Encoding utf8
}

# --- Shortcuts -----------------------------------------------------------------
Write-Host 'Shortcuts...'
$shell = New-Object -ComObject WScript.Shell
$places = @(
	@{ Location = 'UserDesktop'; Path = [Environment]::GetFolderPath('Desktop'); Recurse = $false },
	@{ Location = 'PublicDesktop'; Path = [Environment]::GetFolderPath('CommonDesktopDirectory'); Recurse = $false },
	@{ Location = 'UserStartMenu'; Path = [Environment]::GetFolderPath('Programs'); Recurse = $true },
	@{ Location = 'CommonStartMenu'; Path = [Environment]::GetFolderPath('CommonPrograms'); Recurse = $true }
)
function Get-ShortcutTarget([IO.FileInfo]$File) {
	if ($File.Extension -eq '.lnk') {
		$l = $shell.CreateShortcut($File.FullName)
		return @{ Target = $l.TargetPath; Arguments = $l.Arguments; WorkingDir = $l.WorkingDirectory }
	}
	$url = (Select-String -LiteralPath $File.FullName -Pattern '^URL=(.*)$' | Select-Object -First 1).Matches.Groups[1].Value
	return @{ Target = $url; Arguments = $null; WorkingDir = $null }
}
$sc = foreach ($p in $places) {
	if (-not $p.Path -or -not (Test-Path $p.Path)) { continue }
	Get-ChildItem -Path (Join-Path $p.Path '*') -Include *.lnk, *.url -Recurse:$p.Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
		$t = Get-ShortcutTarget $_
		[pscustomobject]@{
			Location     = $p.Location
			SubFolder    = $_.DirectoryName.Substring($p.Path.Length).TrimStart('\')
			Name         = $_.BaseName
			Type         = $_.Extension
			Target       = $t.Target
			Arguments    = $t.Arguments
			WorkingDir   = $t.WorkingDir
			TargetExists = if ($t.Target -and $t.Target -notmatch '^[a-z][a-z0-9+.-]*:(?!\\)') { Test-Path -LiteralPath $t.Target } else { $null }
		}
	}
}
Save-Csv 'shortcuts.csv' $sc

# --- Portable folders ----------------------------------------------------------
Write-Host 'Portable folders...'
# One row per folder on level 1; a folder whose name starts with "_" is a group, so its subfolders get rows too.
function Get-FolderRow([IO.DirectoryInfo]$Dir, [string]$Root) {
	$files = Get-ChildItem -LiteralPath $Dir.FullName -Recurse -File -Force -ErrorAction SilentlyContinue
	$exe = $files | Where-Object { $_.Extension -eq '.exe' -and $_.Name -notmatch 'unins|setup|update|crash|helper|install' } |
		Sort-Object { $_.FullName.Split('\').Count }, { - $_.Length } | Select-Object -First 1
	[pscustomobject]@{
		Root           = $Root
		Folder         = $Dir.FullName.Substring($Root.Length).TrimStart('\')
		SizeMB         = [math]::Round((($files | Measure-Object Length -Sum).Sum) / 1MB)
		MainExe        = if ($exe) { $exe.FullName.Substring($Dir.FullName.Length).TrimStart('\') } else { '' }
		HasUninstaller = [bool]($files | Where-Object { $_.Name -match '^unins\d*\.exe$|^Uninstall .*\.exe$' } | Select-Object -First 1)
	}
}
$pf = foreach ($root in $portableDirs) {
	if (-not (Test-Path $root)) { Write-Warning "Portable folder not found: $root"; continue }
	foreach ($d in Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue) {
		Get-FolderRow $d $root
		if ($d.Name.StartsWith('_')) {
			Get-ChildItem -LiteralPath $d.FullName -Directory -ErrorAction SilentlyContinue | ForEach-Object { Get-FolderRow $_ $root }
		}
	}
}
Save-Csv 'portable-folders.csv' $pf

# --- VS Code -------------------------------------------------------------------
$code = Invoke-Tool 'code' @('--list-extensions', '--show-versions')
if ($null -ne $code) {
	Write-Host 'VS Code...'
	Save-Text 'vscode-extensions.txt' ($code | Where-Object { $_ -match '^[\w.-]+\.[\w.-]+@' })
}

# --- Visual Studio -------------------------------------------------------------
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (Test-Path $vswhere) {
	Write-Host 'Visual Studio...'
	$vsJson = & $vswhere -all -prerelease -products * -format json
	Save-Text 'visualstudio.json' $vsJson
	# The selected workloads and components, read from the installer state file (no installer UI, no elevation).
	foreach ($i in ($vsJson | ConvertFrom-Json)) {
		$state = "$env:ProgramData\Microsoft\VisualStudio\Packages\_Instances\$($i.instanceId)\state.json"
		if (-not (Test-Path $state)) { Write-Warning "No state.json for $($i.displayName)"; continue }
		$ids = (Get-Content $state -Raw | ConvertFrom-Json).selectedPackages | ForEach-Object { $_.id } | Sort-Object -Unique
		[ordered]@{ version = '1.0'; components = @($ids) } | ConvertTo-Json |
			Out-File (Join-Path $OutDir ('vs-{0}.vsconfig' -f (Get-Slug $i.displayName))) -Encoding utf8
	}
	$ext = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\VisualStudio\*\Extensions" -Filter extension.vsixmanifest -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
		try {
			[xml]$vsix = Get-Content -LiteralPath $_.FullName -Raw
			$meta = $vsix.PackageManifest.Metadata
			[pscustomobject]@{
				VsInstance = ($_.FullName -replace '^.*\\VisualStudio\\([^\\]+)\\Extensions.*$', '$1')
				Name       = $meta.DisplayName
				Id         = $meta.Identity.Id
				Version    = $meta.Identity.Version
				Publisher  = $meta.Identity.Publisher
			}
		} catch { }
	}
	Save-Csv 'vs-extensions.csv' ($ext | Sort-Object VsInstance, Name)
}

# --- Browser extensions --------------------------------------------------------
Write-Host 'Browsers...'
function Resolve-ExtName([string]$Dir, [string]$Name) {
	if ($Name -notmatch '^__MSG_(.+)__$') { return $Name }
	$key = $Matches[1]
	foreach ($loc in 'en', 'en_US', 'en_GB') {
		$f = Join-Path $Dir "_locales\$loc\messages.json"
		if (-not (Test-Path $f)) { continue }
		$msgs = Get-Content $f -Raw | ConvertFrom-Json
		$hit = $msgs.PSObject.Properties | Where-Object { $_.Name -ieq $key } | Select-Object -First 1
		if ($hit) { return $hit.Value.message }
	}
	return $Name
}
$chromium = @(
	@{ Browser = 'Chrome'; Root = "$env:LOCALAPPDATA\Google\Chrome\User Data" },
	@{ Browser = 'Edge'; Root = "$env:LOCALAPPDATA\Microsoft\Edge\User Data" },
	@{ Browser = 'Brave'; Root = "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data" },
	@{ Browser = 'Vivaldi'; Root = "$env:LOCALAPPDATA\Vivaldi\User Data" }
)
$be = @(foreach ($b in $chromium) {
	if (-not (Test-Path $b.Root)) { continue }
	foreach ($prof in Get-ChildItem $b.Root -Directory | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' }) {
		foreach ($e in Get-ChildItem (Join-Path $prof.FullName 'Extensions') -Directory -ErrorAction SilentlyContinue) {
			$verDir = Get-ChildItem $e.FullName -Directory | Sort-Object Name -Descending | Select-Object -First 1
			if (-not $verDir) { continue }
			$mf = Join-Path $verDir.FullName 'manifest.json'
			if (-not (Test-Path $mf)) { continue }
			$manifest = Get-Content $mf -Raw | ConvertFrom-Json
			[pscustomobject]@{ Browser = $b.Browser; Profile = $prof.Name; Id = $e.Name; Name = (Resolve-ExtName $verDir.FullName $manifest.name); Version = $manifest.version }
		}
	}
})
$ffRoot = "$env:APPDATA\Mozilla\Firefox\Profiles"
if (Test-Path $ffRoot) {
	foreach ($prof in Get-ChildItem $ffRoot -Directory) {
		$f = Join-Path $prof.FullName 'extensions.json'
		if (-not (Test-Path $f)) { continue }
		$be += (Get-Content $f -Raw | ConvertFrom-Json).addons | Where-Object { $_.location -eq 'app-profile' } | ForEach-Object {
			[pscustomobject]@{ Browser = 'Firefox'; Profile = $prof.Name; Id = $_.id; Name = $_.defaultLocale.name; Version = $_.version }
		}
	}
}
Save-Csv 'browser-extensions.csv' ($be | Sort-Object Browser, Profile, Name)

# --- Development tools ---------------------------------------------------------
Write-Host 'Development tools...'
$txt = [System.Collections.Generic.List[string]]::new()
function Add-Output([string]$Title, $Lines) { if ($null -ne $Lines) { $txt.Add("## $Title"); $Lines | ForEach-Object { $txt.Add($_) } } }
$dev = [ordered]@{}

$out = @(Invoke-Tool 'node' @('--version')); Add-Output 'node --version' $out; $dev.node = if ($out.Count) { $out[0] } else { $null }
$out = Invoke-Tool 'npm' @('ls', '-g', '--depth=0', '--json')
if ($out) {
	Add-Output 'npm ls -g --depth=0' $out
	try {
		$deps = ($out -join "`n" | ConvertFrom-Json).dependencies
		$dev.npmGlobal = @($deps.PSObject.Properties | ForEach-Object { "$($_.Name)@$($_.Value.version)" })
	} catch { Write-Warning "npm list not parsed: $_"; $dev.npmGlobal = @() }
}

$out = Invoke-Tool 'uv' @('python', 'list', '--only-installed'); Add-Output 'uv python list --only-installed' $out
if ($out) { $dev.uvPython = @($out | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ -match '^\w+-\d' } | ForEach-Object { ($_ -split '-')[0..1] -join '-' } | Sort-Object -Unique) }
$out = Invoke-Tool 'uv' @('tool', 'list'); Add-Output 'uv tool list' $out
if ($out) { $dev.uvTools = @($out | Where-Object { $_ -match '^\S+ v\d' } | ForEach-Object { ($_ -split ' ')[0] }) }
$out = Invoke-Tool 'pipx' @('list', '--short'); Add-Output 'pipx list --short' $out
if ($out) { $dev.pipx = @($out | Where-Object { $_ -match '^\S+ \S+$' } | ForEach-Object { ($_ -split ' ')[0] }) }
$py = Get-Command python, py -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*\WindowsApps\*' } | Select-Object -First 1
if ($py) {
	$out = @(& $py.Source -m pip list --user --not-required --format=freeze 2>&1 | ForEach-Object { "$_" })
	Add-Output 'pip list --user --not-required' $out
	$dev.pipUser = @($out | Where-Object { $_ -match '^[\w.-]+==' } | ForEach-Object { ($_ -split '==')[0] })
}

$out = Invoke-Tool 'dotnet' @('--list-sdks'); Add-Output 'dotnet --list-sdks' $out
if ($out) { $dev.dotnetSdks = @($out | ForEach-Object { ($_ -split ' ')[0] } | Where-Object { $_ -match '^\d' }) }
$out = Invoke-Tool 'dotnet' @('--list-runtimes'); Add-Output 'dotnet --list-runtimes' $out
if ($out) { $dev.dotnetRuntimes = @($out | ForEach-Object { ($_ -split ' ')[0..1] -join ' ' } | Where-Object { $_ -match '^Microsoft\.' }) }
$out = Invoke-Tool 'dotnet' @('tool', 'list', '-g'); Add-Output 'dotnet tool list -g' $out
if ($out) { $dev.dotnetTools = @($out | Select-Object -Skip 2 | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ }) }

$out = Invoke-Tool 'rustup' @('toolchain', 'list'); Add-Output 'rustup toolchain list' $out
if ($out) { $dev.rustToolchains = @($out | ForEach-Object { ($_ -split ' ')[0] } | Where-Object { $_ }) }
$out = Invoke-Tool 'rustup' @('target', 'list', '--installed'); Add-Output 'rustup target list --installed' $out
if ($out) { $dev.rustTargets = @($out | Where-Object { $_ }) }
$out = Invoke-Tool 'cargo' @('install', '--list'); Add-Output 'cargo install --list' $out
if ($out) { $dev.cargo = @($out | Where-Object { $_ -match '^\S+ v\d' } | ForEach-Object { ($_ -split ' ')[0] }) }

if (Get-Command wsl -ErrorAction SilentlyContinue) {
	$old = [Console]::OutputEncoding
	[Console]::OutputEncoding = [Text.Encoding]::Unicode   # wsl.exe writes UTF-16
	$ver = @(wsl --version 2>&1 | ForEach-Object { "$_" })
	$dl = @(wsl --list --quiet 2>&1 | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
	[Console]::OutputEncoding = $old
	Add-Output 'wsl --version' $ver
	Add-Output 'wsl --list --quiet' $dl
	$dev.wslVersion = ($ver | Where-Object { $_ -match '^WSL' } | Select-Object -First 1) -replace '^[^:]+:\s*', ''
	$dev.wslDistros = @($dl | Where-Object { $_ -notmatch '\s' })
}

$dev | ConvertTo-Json -Depth 4 | Out-File (Join-Path $OutDir 'dev-tools.json') -Encoding utf8
Save-Text 'dev-tools.txt' $txt

Write-Host 'Done.'
