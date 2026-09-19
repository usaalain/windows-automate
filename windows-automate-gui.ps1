#Requires -Version 5.1

<#
.SYNOPSIS
	Launches the windows-automate graphical interface.

.DESCRIPTION
	Imports the WinAutomate.Common module and opens the repository's PowerShell
	WinForms launcher.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$moduleManifest = Join-Path (Join-Path (Join-Path $repoRoot 'modules') 'WinAutomate.Common') 'WinAutomate.Common.psd1'
if (-not (Test-Path -LiteralPath $moduleManifest)) {
	throw "Required module not found at '$moduleManifest'. Run this script from a clone of the windows-automate repository."
}

Import-Module $moduleManifest -Force
Show-WinAutomateGui
