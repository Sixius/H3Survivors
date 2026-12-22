# The game smoke tests, the groups at the same time (one Godot each, as many at
# once as tools\godot-pool.ps1 has slots for).
#
#   tools\smoke.ps1                      # all groups
#   tools\smoke.ps1 run,towns            # only these
#   tools\smoke.ps1 -Times               # with how long each test took
#   tools\smoke.ps1 -Godot C:\path\to\godot_console.exe
#
# Each Godot runs at a fixed 60 frames a second of game time (--fixed-fps), as
# quickly as it can, so waits in game time don't take real time.
#
# Godot is found by tools\find-godot.ps1 (-Godot, else the GODOT environment
# variable, else `godot` on PATH). Exits with 1 on any failure, a script error or
# an ERROR line (push_error or the engine's; see tools\godot-errors.ps1). The groups are the files in test\smoke\
# (see test\smoke.gd, which also runs them one after another, without this).
# A group that fails is run once more: passing then, it is reported as flaky.

param(
    [string[]]$Groups,
    [string]$Godot,
    [switch]$Times
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
. "$PSScriptRoot\godot-pool.ps1"
$Known = Get-ChildItem "$Root\test\smoke\*.gd" | ForEach-Object BaseName | Where-Object { $_ -ne 'smoke_group' }
# "a,b" arrives as one string when called through powershell -File.
$Groups = @($Groups | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $Groups) { $Groups = $Known }
foreach ($Group in $Groups) {
    if ($Known -notcontains $Group) { throw "No smoke group '$Group' (there are: $($Known -join ', '))" }
}

$Logs = Join-Path ([IO.Path]::GetTempPath()) "h3-smoke-$PID"
New-Item -ItemType Directory -Force $Logs | Out-Null
$Watch = [Diagnostics.Stopwatch]::StartNew()
# Runs groups, each in its own Godot, as tools\godot-pool.ps1 has slots free (try 1,
# or 2 for a rerun).
function Invoke-Groups([string[]]$Names, [int]$Try) {
    $Jobs = foreach ($Name in $Names) {
        $Arguments = @('--headless', '--fixed-fps', '60', '--path', '.', '--script', 'test/smoke.gd', '--', "--group=$Name")
        if ($Times) { $Arguments += '--times' }
        @{ Name = "$Name-$Try"; Arguments = $Arguments }
    }
    Invoke-GodotPool $Godot $Root $Logs $Jobs | ForEach-Object { Read-Group ($_.Name -replace '-\d$', '') $_ }
}

# Reads a finished group: Passed, the FAIL lines, the summary, its lines.
function Read-Group([string]$Group, $Run) {
    $Out = $Run.Out
    $Err = $Run.Err
    $Summary = $Out | Where-Object { $_ -match '^smoke ' } | Select-Object -Last 1
    $Fails = @($Err | Where-Object { $_ -match '^FAIL' })
    # A script error stops the test it happens in without failing a check, so
    # the checks after it are never made: it fails the group, with where it was.
    $All = $Out + $Err
    $ScriptErrors = @()
    for ($i = 0; $i -lt $All.Count; $i++) {
        if ($All[$i] -match '^SCRIPT ERROR') { $ScriptErrors += "FAIL: $($All[$i].Trim()) $("$($All[$i + 1])".Trim())" }
    }
    # A push_error() or an engine error is a bug even when every check passed.
    $ScriptErrors += @(& "$PSScriptRoot\godot-errors.ps1" $All | ForEach-Object { "FAIL: $_" })
    $ScriptErrors = @($ScriptErrors | Select-Object -Unique)
    $Fails += $ScriptErrors
    $Passed = $Run.Code -eq 0 -and $Summary -and -not $ScriptErrors
    if (-not $Passed -and -not $Fails) {
        # Stopped without a failed check: a script error, most likely.
        $Fails = @("FAIL: $Group stopped (exit code $($Run.Code)); its last lines:") + ($All | Select-Object -Last 15)
    }
    $Skipped = if ("$Summary" -match '(\d+) skipped without the art') { [int]$Matches[1] } else { 0 }
    [pscustomobject]@{ Group = $Group; Passed = $Passed; Fails = $Fails; Summary = $Summary; Skipped = $Skipped; Out = $Out }
}

# A group that fails is run once more on its own (a fresh seed): failing again is a
# failure; passing then is reported as flaky, with what failed the first time.
$Failed = @()
$Flaky = @()
$Skipped = 0
foreach ($Result in @(Invoke-Groups $Groups 1)) {
    if (-not $Result.Passed) {
        $Again = Invoke-Groups $Result.Group 2
        if ($Again.Passed) {
            $Flaky += $Result.Group
            "FLAKY: $($Result.Group) failed once and passed when run again; the first time:"
            $Result.Fails | ForEach-Object { "  $_" }
            $Result = $Again
        } else {
            $Failed += $Result.Group
            $Result.Fails
        }
    }
    $Skipped += $Result.Skipped
    if ($Times) { $Result.Out | Where-Object { $_ -match '^\s*[\d.]+ s  ' } }
    if ($Result.Summary) { $Result.Summary }
}

Remove-Item -Recurse -Force $Logs
$Seconds = [int]$Watch.Elapsed.TotalSeconds
if ($Failed) {
    "smoke: FAILED in $($Failed -join ', ') ($Seconds s)"
    exit 1
}
$FlakyNote = if ($Flaky) { ", flaky: $($Flaky -join ', ')" } else { '' }
$SkippedNote = if ($Skipped) { ", $Skipped checks skipped without the art" } else { '' }
"smoke: all $($Groups.Count) groups passed$FlakyNote$SkippedNote ($Seconds s)"
