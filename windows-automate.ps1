#Requires -Version 5.1

<#
.SYNOPSIS
	Entry point for the windows-automate scripts.

.DESCRIPTION
	Runs the supported automation actions from a single executable launcher.
	Each action calls the corresponding script in the scripts/ folder.

.PARAMETER Action
	One of: list, inventory, disk, temp, help.

.EXAMPLE
	.\windows-automate.ps1 -Action list

.EXAMPLE
	.\windows-automate.ps1 -Action inventory -OutputPath .\output\inventory.json

.EXAMPLE
	.\windows-automate.ps1 -Action disk -FailOnWarning
#>
[CmdletBinding()]
param(
	[Parameter(Position = 0)]
	[ValidateSet('list', 'inventory', 'disk', 'temp', 'help')]
	[string]$Action = 'list',

	[Parameter()]
	[string]$ComputerName = $env:COMPUTERNAME,

	[Parameter()]
	[switch]$IncludeHotfixes,

	[Parameter()]
	[string]$OutputPath,

	[Parameter()]
	[ValidateRange(1, 99)]
	[int]$WarningPercentFree,

	[Parameter()]
	[ValidateRange(1, 99)]
	[int]$CriticalPercentFree,

	[Parameter()]
	[string[]]$Path,

	[Parameter()]
	[ValidateRange(0, 3650)]
	[int]$OlderThanDays,

	[Parameter()]
	[switch]$IncludeWindowsTemp,

	[Parameter()]
	[switch]$Force,

	[Parameter()]
	[switch]$FailOnWarning
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Show-Usage {
	@'
Usage:
  .\windows-automate.ps1 -Action list
  .\windows-automate.ps1 -Action inventory [-ComputerName <host>] [-IncludeHotfixes] [-OutputPath <path>]
  .\windows-automate.ps1 -Action disk [-WarningPercentFree <n>] [-CriticalPercentFree <n>] [-ComputerName <host>] [-OutputPath <path>] [-FailOnWarning]
  .\windows-automate.ps1 -Action temp [-Path <dir>] [-OlderThanDays <n>] [-IncludeWindowsTemp] [-Force]

Available actions:
  list       Show the available commands.
  inventory  Capture machine inventory to the console or a file.
  disk       Report fixed-drive free space and status.
  temp       Preview or remove stale temp files.
  help       Print this usage text.
'@ | Write-Output
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$scriptDir = Join-Path $repoRoot 'scripts'

switch ($Action) {
	'help' {
		Show-Usage
		return
	}

	'list' {
		@(
			[pscustomobject]@{ Action = 'inventory'; Description = 'Collect a machine snapshot and optionally export it.' },
			[pscustomobject]@{ Action = 'disk'; Description = 'Report logical disk free space and thresholds.' },
			[pscustomobject]@{ Action = 'temp'; Description = 'Preview or delete stale files in temp paths.' }
		) | Format-Table -AutoSize
		return
	}
}

$inventoryScript = Join-Path $scriptDir 'Get-MachineInventory.ps1'
$diskScript = Join-Path $scriptDir 'Get-DiskSpaceReport.ps1'
$tempScript = Join-Path $scriptDir 'Clear-TempFiles.ps1'

foreach ($candidate in @($inventoryScript, $diskScript, $tempScript)) {
	if (-not (Test-Path -LiteralPath $candidate)) {
		throw "Required script missing: $candidate"
	}
}

$scriptArgs = @{}
if ($PSBoundParameters.ContainsKey('ComputerName')) {
	$scriptArgs['ComputerName'] = $ComputerName
}
if ($PSBoundParameters.ContainsKey('IncludeHotfixes')) {
	$scriptArgs['IncludeHotfixes'] = $true
}
if ($PSBoundParameters.ContainsKey('OutputPath')) {
	$scriptArgs['OutputPath'] = $OutputPath
}
if ($PSBoundParameters.ContainsKey('WarningPercentFree')) {
	$scriptArgs['WarningPercentFree'] = $WarningPercentFree
}
if ($PSBoundParameters.ContainsKey('CriticalPercentFree')) {
	$scriptArgs['CriticalPercentFree'] = $CriticalPercentFree
}
if ($PSBoundParameters.ContainsKey('Path')) {
	$scriptArgs['Path'] = $Path
}
if ($PSBoundParameters.ContainsKey('OlderThanDays')) {
	$scriptArgs['OlderThanDays'] = $OlderThanDays
}
if ($PSBoundParameters.ContainsKey('IncludeWindowsTemp')) {
	$scriptArgs['IncludeWindowsTemp'] = $true
}
if ($PSBoundParameters.ContainsKey('Force')) {
	$scriptArgs['Force'] = $true
}
if ($PSBoundParameters.ContainsKey('FailOnWarning')) {
	$scriptArgs['FailOnWarning'] = $true
}

switch ($Action) {
	'inventory' {
		& $inventoryScript @scriptArgs
		return
	}

	'disk' {
		& $diskScript @scriptArgs
		return
	}

	'temp' {
		& $tempScript @scriptArgs
		return
	}

	default {
		Show-Usage
		throw "Unsupported action '$Action'."
	}
}
