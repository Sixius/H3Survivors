# Looks for what a gamepad (or the arrow keys) can't reach in the game's windows
# (tools/pad_check.gd): about a minute, no window. Prints LOST (nothing has the
# focus), FAR (a button that could have the focus, never come to), MOUSE (only
# for the mouse or the gamepad's pointer) and CARD (right-click cards only they
# reach). Only LOST and FAR may be faults, and some are states only the picture
# tool makes. Not part of tools\check.ps1; run it after changing a window's buttons.
#
#   tools\pad-check.ps1
#   tools\pad-check.ps1 town options    # some of tools\ui-shots.ps1's sets
#   tools\pad-check.ps1 -All            # MOUSE and CARD too

[CmdletBinding(PositionalBinding = $false)]
param([string]$Godot, [switch]$All, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Sets = @())
$ErrorActionPreference = 'Stop'
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
$Root = Split-Path $PSScriptRoot -Parent
# Three at once, each about as long.
$Sets = @($Sets | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$Parts = @(if ($Sets.Count) { , $Sets } else {
    @('hud', 'level_up', 'hero', 'options', 'menu'), @('end', 'new_game', 'places'),
    @('town', 'artifacts', 'browsers', 'chances', 'scores', 'spell_book')
})
$Runs = foreach ($Part in $Parts) {
    $Log = [IO.Path]::GetTempFileName()
    $Arguments = @('--headless', '--fixed-fps', '60', '--resolution', '1280x720', '--path', "`"$Root`"",
        '--script', 'res://tools/pad_check.gd', '--') + $Part
    @{ Log = $Log; Process = Start-Process $Godot -ArgumentList $Arguments -NoNewWindow -PassThru `
            -RedirectStandardOutput $Log -RedirectStandardError "$Log.err" }
}
$Failed = $false
foreach ($Run in $Runs) {
    if (-not $Run.Process.WaitForExit(180000)) { Stop-Process -Id $Run.Process.Id -Force }
    $Lines = @(Get-Content $Run.Log)
    $Lines | Where-Object { $_ -like 'PAD *' -and ($All -or $_ -match '^PAD (LOST|FAR) ') } | Write-Output
    # A script error loses a window's findings, though the last line still comes.
    $Errors = @(Get-Content "$($Run.Log).err" | Where-Object { $_ -match '^SCRIPT ERROR' })
    if ($Errors.Count -or -not ($Lines | Where-Object { $_ -match '^pad_check: \d+ findings' })) {
        $Lines | Where-Object { $_ -like 'pad_check: no set*' } | Write-Output
        $Errors | Select-Object -First 5 | Write-Output
        $Failed = $true
    }
    Remove-Item $Run.Log, "$($Run.Log).err" -Confirm:$false
}
if ($Failed) { Write-Output 'pad-check did not finish'; exit 1 }
