# Plays the game through with the autoplay bot and the window tools, counting
# every file they load, so the Assets editor tab (tools/assets_page.py) can show
# what the game really uses ("Seen by the bot") beyond the names in its code.
#
#   tools\asset-sweep.ps1                  # a run with one Hero of each Town, 2 Months each, and the window tools
#   tools\asset-sweep.ps1 -Months 1 -Towns 4
#   tools\asset-sweep.ps1 -NoWindows       # only the bot (no window opens)
#   tools\asset-sweep.ps1 -Clear           # forget earlier sweeps first
#
# Each run counts into its own file in user_data\asset_use\ of this checkout
# (AssetUse, through the H3_ASSET_USE environment variable); a sweep adds to
# what earlier ones saw. The bot can't die (--god), and every second run has the
# Grail buildings, so Ultimate's parts show too. The window tools open off the
# screen, one after another.

param(
    [int]$Months = 2,
    [int]$Towns = 99,
    [int]$Parallel = 4,
    [switch]$NoWindows,
    [switch]$Clear,
    [string]$Godot,
    [int]$Minutes = 30
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
$Out = Join-Path $Root 'user_data\asset_use'
if ($Clear -and (Test-Path $Out)) { Remove-Item "$Out\*.json" -Force }
New-Item -ItemType Directory -Force $Out | Out-Null
$Logs = Join-Path ([IO.Path]::GetTempPath()) "h3-asset-sweep-$PID"
New-Item -ItemType Directory -Force $Logs | Out-Null

# The first playable Hero of each Town.
$Heroes = (Get-Content (Join-Path $Root 'data\heroes.json') -Raw | ConvertFrom-Json).heroes |
    Where-Object { $_.status -eq 'enabled' } | Group-Object town | ForEach-Object { $_.Group[0].id } | Select-Object -First $Towns

# Starts a Godot run in the background, its output to a file named for it.
function Start-Run([string]$Name, [string[]]$Arguments) {
    $env:H3_ASSET_USE = Join-Path $Out "$Name.json"
    try {
        Start-Process $Godot -ArgumentList $Arguments -WorkingDirectory $Root -NoNewWindow -PassThru `
            -RedirectStandardOutput "$Logs\$Name.out" -RedirectStandardError "$Logs\$Name.err"
    } finally {
        Remove-Item Env:H3_ASSET_USE
    }
}

# Waits for a run and gives its exit code and output.
function Wait-Run($Run) {
    if (-not $Run.Process.WaitForExit($Minutes * 60 * 1000)) {
        $Run.Process.Kill(); $Run.Process.WaitForExit()
        "  $($Run.Name): stopped after $Minutes minutes"
    } else {
        $Ended = "$(Get-Content "$Logs\$($Run.Name).out" -ErrorAction SilentlyContinue | Where-Object { $_ -match '^Ended: ' } | Select-Object -Last 1)"
        "  $($Run.Name): done$(if ($Ended) { ' (' + ($Ended -replace '^Ended: ', '') + ')' })"
    }
}

$Watch = [Diagnostics.Stopwatch]::StartNew()
"Bot runs: $($Heroes.Count), $Months Month(s) each, $Parallel at a time"
$Running = @()
$Index = 0
foreach ($Hero in $Heroes) {
    $Index++
    $Arguments = @('--headless', '--fixed-fps', '60', '--path', '.', '--', "--autoplay=$Months", '--god',
        "--seed=$Index", "--hero=$Hero", "--slot=sweep-$Hero-$PID")
    if ($Index % 2 -eq 0) { $Arguments += '--grails=99' }
    $Running += [pscustomobject]@{ Name = "bot-$Hero"; Process = (Start-Run "bot-$Hero" $Arguments) }
    if ($Running.Count -ge $Parallel) { Wait-Run $Running[0]; $Running = @($Running | Select-Object -Skip 1) }
}
foreach ($Run in $Running) { Wait-Run $Run }

if (-not $NoWindows) {
    "Window tools"
    $Shots = Join-Path $Logs 'shots'
    foreach ($Tool in 'window_shots', 'ultimate_shots', 'secondary_hero_shots', 'ultimate_notes_shot', 'playtest_shots') {
        if (-not (Test-Path (Join-Path $Root "tools\$Tool.gd"))) { continue }
        New-Item -ItemType Directory -Force "$Shots\$Tool" | Out-Null
        $Arguments = @('--path', '.', '--position', '-20000,-20000', '--script', "tools/$Tool.gd", '--', "$Shots\$Tool")
        Wait-Run ([pscustomobject]@{ Name = "tool-$Tool"; Process = (Start-Run "tool-$Tool" $Arguments) })
    }
}

$Files = @{}
foreach ($Log in Get-ChildItem $Out -Filter *.json) {
    try { (Get-Content $Log.FullName -Raw | ConvertFrom-Json).files.PSObject.Properties.Name | ForEach-Object { $Files[$_] = $true } } catch {}
}
"Sweep done in $([int]$Watch.Elapsed.TotalMinutes) min: $($Files.Count) files seen in all, kept in $Out. Rescan the Assets tab."
Remove-Item $Logs -Recurse -Force -ErrorAction SilentlyContinue
