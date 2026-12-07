# The game smoke tests, every group at the same time (one Godot each).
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
# Starts one Godot for a group; its output goes to files (try 1, or 2 for a rerun).
function Start-Group([string]$Group, [int]$Try) {
    $Arguments = @('--headless', '--fixed-fps', '60', '--path', '.', '--script', 'test/smoke.gd', '--', "--group=$Group")
    if ($Times) { $Arguments += '--times' }
    $Process = Start-Process $Godot -ArgumentList $Arguments -WorkingDirectory $Root -NoNewWindow -PassThru `
        -RedirectStandardOutput "$Logs\$Group-$Try.out" -RedirectStandardError "$Logs\$Group-$Try.err"
    # Without the handle held, a finished process has no exit code to read.
    $null = $Process.Handle
    [pscustomobject]@{ Group = $Group; Try = $Try; Process = $Process }
}

# Waits for a group and reads it: Passed, the FAIL lines, the summary, its lines.
function Read-Group($Run) {
    $Run.Process.WaitForExit()
    $Out = @(Get-Content "$Logs\$($Run.Group)-$($Run.Try).out" -ErrorAction SilentlyContinue)
    $Err = @(Get-Content "$Logs\$($Run.Group)-$($Run.Try).err" -ErrorAction SilentlyContinue)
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
    $Passed = $Run.Process.ExitCode -eq 0 -and $Summary -and -not $ScriptErrors
    if (-not $Passed -and -not $Fails) {
        # Stopped without a failed check: a script error, most likely.
        $Fails = @("FAIL: $($Run.Group) stopped (exit code $($Run.Process.ExitCode)); its last lines:") + ($All | Select-Object -Last 15)
    }
    [pscustomobject]@{ Passed = $Passed; Fails = $Fails; Summary = $Summary; Out = $Out }
}

$Runs = foreach ($Group in $Groups) { Start-Group $Group 1 }

# A group that fails is run once more on its own (a fresh seed): failing again is a
# failure; passing then is reported as flaky, with what failed the first time.
$Failed = @()
$Flaky = @()
foreach ($Run in $Runs) {
    $Result = Read-Group $Run
    if (-not $Result.Passed) {
        $Again = Read-Group (Start-Group $Run.Group 2)
        if ($Again.Passed) {
            $Flaky += $Run.Group
            "FLAKY: $($Run.Group) failed once and passed when run again; the first time:"
            $Result.Fails | ForEach-Object { "  $_" }
            $Result = $Again
        } else {
            $Failed += $Run.Group
            $Result.Fails
        }
    }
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
"smoke: all $($Groups.Count) groups passed$FlakyNote ($Seconds s)"
