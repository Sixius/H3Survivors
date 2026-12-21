# Looks for cut and badly wrapped text in the game's windows and cards
# (tools/text_check.gd): about a minute, no pictures. Prints each text that is
# cut (CUT), drawn past its box (OVER), higher than its box (TALL) or leaves a
# lone word on its last line (ORPHAN), and exits 1 if there is any. -Wraps also
# lists the texts that wrap at all, which is no fault. Not part of
# tools\check.ps1; run it after changing a window, a card or a UI text.
#
#   tools\text-check.ps1
#   tools\text-check.ps1 -Wraps

[CmdletBinding()]
param([string]$Godot, [switch]$Wraps)
$ErrorActionPreference = 'Stop'
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
$Root = Split-Path $PSScriptRoot -Parent
$ErrorActionPreference = 'Continue'
$Lines = @(& $Godot --headless --path $Root -s res://tools/text_check.gd 2>&1 | ForEach-Object { "$_" })
$ErrorActionPreference = 'Stop'
$Summary = @($Lines | Where-Object { $_ -like 'text_check: *' })
if ($Summary.Count -eq 0) {
    $Lines | Select-Object -Last 15 | Write-Output
    Write-Output 'text-check did not finish'
    exit 1
}
$Found = @($Lines | Where-Object { $_ -like 'TEXT *' } | ForEach-Object { $_.Substring(5) })
$Faults = @($Found | Where-Object { $_ -notlike 'WRAP *' })
$Faults | Sort-Object | Write-Output
if ($Wraps) { $Found | Where-Object { $_ -like 'WRAP *' } | Sort-Object | Write-Output }
Write-Output "$($Summary[0]): $($Faults.Count) faults, $($Found.Count - $Faults.Count) wraps"
if ($Faults.Count -gt 0) { exit 1 }
