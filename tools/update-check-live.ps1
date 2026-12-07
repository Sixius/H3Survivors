# Runs the game's own update check against GitHub, as if this were the given
# version, and prints what it found (tools/update_check_live.gd):
#
#   tools\update-check-live.ps1 0.5.19    # as 0.5.19: "Newer: 0.5.20 (<release page>)"
#   tools\update-check-live.ps1           # as project.godot's version
#
# Goes online once, through UpdateCheck. Exits with 1 when the check got no answer.
# Godot is found by tools\find-godot.ps1.
param(
    [string]$As,
    [string]$Godot
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
$Arguments = @('--headless', '--path', $Root, '--script', 'tools/update_check_live.gd', '--')
if ($As) { $Arguments += "--as=$As" }
# Godot's banner left out; errors (on stderr) still show.
& $Godot @Arguments | Where-Object { $_ -and $_ -notmatch '^Godot Engine v' }
exit $LASTEXITCODE
