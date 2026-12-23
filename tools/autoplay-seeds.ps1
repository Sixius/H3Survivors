# The balance bot on several seeds, one line each: for "before and after" a
# balance change.
#
#   tools\autoplay-seeds.ps1                          # seeds 1 to 4 on Normal
#   tools\autoplay-seeds.ps1 -Seeds 1,2 -Difficulty hard
#   tools\autoplay-seeds.ps1 -Extra '--god','--plus=2'   # more options for the bot
#   tools\autoplay-seeds.ps1 -Extra '--abilities-off=all' # without enemy creatures' abilities (or ids with commas)
#   tools\autoplay-seeds.ps1 -Full                    # each run's whole report too
#   tools\autoplay-seeds.ps1 -Minutes 30              # how long a run may take (20) before it is stopped
#   tools\autoplay-seeds.ps1 -Town built -Difficulty expert   # the Town starts as autoplay.towns' profile
#   tools\autoplay-seeds.ps1 -Export .runs\bot        # each run also written there, for tools/run_report.py
#   tools\autoplay-seeds.ps1 -Release                 # in a release build (tools\bot-build.ps1): the same games, sooner
#
# The runs go at the same time, each with a save folder of its own (the bot's
# --slot option), so the whole set takes about as long as its longest run. With the
# environment variable H3_GODOT_SLOTS set (3, say) no more than that many run at once,
# the checks' Godots counted in (tools\godot-pool.ps1).
# Godot is found by tools\find-godot.ps1. Exits with 1 when a run gives no report
# or prints an error (push_error, the engine's, a script error; see tools\godot-errors.ps1).
# A release build plays on past a script error without a word: after a change to
# scripts, play a seed without -Release too.

param(
    [string[]]$Seeds = @('1', '2', '3', '4'),
    [string]$Difficulty,
    [string[]]$Extra = @(),
    [string]$Godot,
    [switch]$Full,
    [int]$Minutes = 20,
    [string]$Town,
    [string]$Export,
    [switch]$Release
)
$ErrorActionPreference = 'Stop'
# "2,4" arrives as one string when called through powershell -File.
$Seeds = @($Seeds | ForEach-Object { $_ -split ',' } | Where-Object { $_ } | ForEach-Object { [int]$_ })
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
. "$PSScriptRoot\godot-pool.ps1"
$Logs = Join-Path ([IO.Path]::GetTempPath()) "h3-autoplay-$PID"
New-Item -ItemType Directory -Force $Logs | Out-Null

# An exported build takes no --path. Its art stays in the checkout, and its user
# folder is its own (the player's save lies in the usual one).
$Path, $Environment = @('--path', '.'), @{}
if ($Release) {
    $Godot = & "$PSScriptRoot\bot-build.ps1" $Godot
    $Path = @()
    $Environment = @{ APPDATA = "$(Split-Path $Godot)\appdata"; H3_BOT_ART = "$Root\assets\imported\" -replace '\\', '/' }
}

$Jobs = foreach ($Seed in $Seeds) {
    $Arguments = @('--headless', '--fixed-fps', '60') + $Path + @('--', '--autoplay', "--seed=$Seed", "--slot=seed$Seed-$PID")
    if ($Difficulty) { $Arguments += "--difficulty=$Difficulty" }
    if ($Town) { $Arguments += "--town=$Town" }
    if ($Export) {
        $Folder = if ([IO.Path]::IsPathRooted($Export)) { $Export } else { Join-Path $Root $Export }
        $Arguments += "--export=$([IO.Path]::GetFullPath($Folder))"
    }
    $Arguments += $Extra
    @{ Name = "$Seed"; Arguments = $Arguments }
}

$Broken = $false
# A run that never ends (a script error leaves the game idling) is stopped.
foreach ($Run in Invoke-GodotPool $Godot $Root $Logs @($Jobs) -Minutes $Minutes -Unshared:(-not $env:H3_GODOT_SLOTS) -Environment $Environment) {
    $Seed, $Out, $Err = $Run.Name, $Run.Out, $Run.Err
    # A push_error(), an engine error or a script error is a bug even when the run ended.
    $Errors = @(& "$PSScriptRoot\godot-errors.ps1" ($Out + $Err))
    $Errors += @(($Out + $Err) | Where-Object { $_ -match '^SCRIPT ERROR' } | ForEach-Object { $_.Trim() })
    $Errors = @($Errors | Select-Object -Unique)
    $Ended = "$($Out | Where-Object { $_ -match '^Ended: ' } | Select-Object -Last 1)" -replace '^Ended: ', ''
    $Level = "$($Out | Where-Object { $_ -match '^Level reached: ' } | Select-Object -Last 1)"
    if ($Ended) {
        "seed ${Seed}: $Ended. $Level"
        if ($Full) { $Out | Where-Object { $_ }; '' }
    } else {
        $Broken = $true
        "seed ${Seed}: no report; its last lines:"
        ($Out + $Err) | Select-Object -Last 15 | ForEach-Object { "    $_" }
    }
    if ($Errors) {
        $Broken = $true
        "seed ${Seed}: $($Errors.Count) error(s):"
        $Errors | Select-Object -First 10 | ForEach-Object { "    $_" }
    }
}
Remove-Item -Recurse -Force $Logs -ErrorAction SilentlyContinue
if ($Broken) { exit 1 }
