# Takes pictures of the game's screens in set states (tools/ui_shots.gd), for a
# before and after of a UI change. A Godot window opens on the left screen for
# a few minutes; the real mouse is never moved. The pictures show HoMM3's art,
# so they go outside the project: %TEMP%\h3-ui-shots\<Name> unless -Out says
# otherwise. Not part of tools\check.ps1.
#
#   tools\ui-shots.ps1 before -Checkout C:\AI\Workspace\H3Survivors\main
#   tools\ui-shots.ps1 after
#   python tools\compare_shots.py before after
#
# -Sets: some of hud level_up hero end new_game town places spell_book skills spells artifacts options creatures browsers chances scores menu ground arrows siege_won siege_walls siege_gates shroud market (all
#        without it; places alone takes about three minutes).
# -Checkout: the game to picture, another checkout of the project (main, for
#        the "before"); this one without it. The shot script is always this
#        checkout's, so both sides are taken the same way. That checkout's
#        tools/window_shots.gd must have _prepare (any from 2026-12-20 on).
# -Art:  a folder made by the importer's --out, whose ui/ pictures stand in for
#        the imported ones: new art seen before it is imported for every checkout.
# -Seed: the run's seed, so the map under the windows is the same on both sides.

[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)][string]$Name,
    [string[]]$Sets = @(),
    [string]$Checkout,
    [string]$Out,
    [string]$Art,
    [int]$Seed = 7,
    [int]$TimeoutSeconds = 900,
    [string]$Godot
)
$ErrorActionPreference = 'Stop'
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
$Root = Split-Path $PSScriptRoot -Parent
if (-not $Checkout) { $Checkout = $Root }
$Checkout = (Resolve-Path $Checkout).Path
if (-not $Out) { $Out = Join-Path $env:TEMP "h3-ui-shots\$Name" }
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
# Old pictures of the sets asked for would pass for new ones.
$Old = if ($Sets.Count) { $Sets | ForEach-Object { Get-ChildItem $Out -Filter "${_}_*.png" } } else { Get-ChildItem $Out -Filter '*.png' }
$Old | Remove-Item -Confirm:$false

$Log = Join-Path $Out 'ui_shots.log'
# A fixed frame time: every picture is taken at the same moment of the game's
# animations on both sides, so they differ only where the change is.
$Arguments = @('--fixed-fps', '60', '--path', "`"$Checkout`"", '--position', '10,60', '--resolution', '1280x720',
    '--script', "`"$PSScriptRoot\ui_shots.gd`"", '--', "`"$Out`"", "--seed=$Seed") + $(if ($Art) { "`"--art=$Art`"" }) + $Sets
$Process = Start-Process $Godot -ArgumentList $Arguments -NoNewWindow -PassThru `
    -RedirectStandardOutput $Log -RedirectStandardError "$Log.err"
# A script error leaves Godot waiting for ever: stopped after the time allowed.
if (-not $Process.WaitForExit($TimeoutSeconds * 1000)) {
    Stop-Process -Id $Process.Id -Force
    Write-Output "ui-shots: stopped after $TimeoutSeconds seconds (a script error? see $Log.err)"
}
$Lines = @(Get-Content $Log -ErrorAction SilentlyContinue) + @(Get-Content "$Log.err" -ErrorAction SilentlyContinue)
$Lines | Where-Object { $_ -match '^SCRIPT ERROR|^\s+at: .*\(res://|^ui_shots: no ' } | Select-Object -First 20 | Write-Output
$Done = @($Lines | Where-Object { $_ -like 'ui_shots: * pictures in *' })
if ($Done.Count -eq 0) {
    Write-Output "ui-shots did not finish ($((Get-ChildItem $Out -Filter '*.png').Count) pictures in $Out)"
    exit 1
}
Write-Output $Done[0]
