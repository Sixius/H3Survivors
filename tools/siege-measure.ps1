# The balance bot at the enemy castle, for "before and after" a change to sieges:
# the same Hero, garrisons and seeds each time (tools\siege_bot.gd says how it fights).
#
#   tools\siege-measure.ps1 -Out .runs\siege-before.json
#   tools\siege-measure.ps1 -Out .runs\siege-after.json -Against .runs\siege-before.json
#   tools\siege-measure.ps1 -Castles necropolis -Difficulties hard -Seeds 1,2
#   tools\siege-measure.ps1 -Week 8 -Level 25 -Town half      # another Hero, another Week
#
# Castles: those whose shooters have abilities of their own, unless given.
# At 30 frames a second, no more than four at once (sharing the checks' slots,
# tools\godot-pool.ps1): 60 sieges take about five minutes. Lost is Hit Points
# lost, in % of the Hero's most (mending can bring it over 100), +- its standard
# error; Levels is how many the slain's Experience brings the Hero. -Plus sets the
# Impossible+ tier. Exits with 1 when a siege gives no line or a script fails in it.

param(
    [string[]]$Castles = @('castle', 'rampart', 'inferno', 'necropolis'),
    [string[]]$Difficulties = @('normal', 'hard', 'impossible'),
    [string[]]$Seeds = @('1', '2', '3', '4', '5'),
    [int]$Week = 5,
    [int]$Level = 16,
    [int]$Plus = 0,
    [string]$Town = 'built',
    [string]$Hero = 'adelaide',
    [string]$Out,
    [string]$Against,
    [string]$Godot
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
. "$PSScriptRoot\godot-pool.ps1"
if (-not $env:H3_GODOT_SLOTS) { $env:H3_GODOT_SLOTS = '4' }
# "2,4" arrives as one string when called through powershell -File.
$Castles, $Difficulties, $Seeds = @($Castles, $Difficulties, $Seeds) | ForEach-Object { , @($_ -split ',' | Where-Object { $_ }) }
$Logs = Join-Path ([IO.Path]::GetTempPath()) "h3-siege-$PID"
New-Item -ItemType Directory -Force $Logs | Out-Null

$Jobs = foreach ($Difficulty in $Difficulties) { foreach ($Castle in $Castles) { foreach ($Seed in $Seeds) {
    $Name = "$Castle-$Difficulty-$Seed"
    @{ Name = $Name; Arguments = @('--headless', '--fixed-fps', '30', '--path', '.', 'res://tools/siege_bot.tscn', '--',
            "--castle=$Castle", "--difficulty=$Difficulty", "--seed=$Seed", "--week=$Week", "--level=$Level",
            "--town=$Town", "--hero=$Hero", "--slot=siege-$Name-$PID", "--plus=$Plus") }
} } }
$Broken = $false
$Sieges = foreach ($Run in Invoke-GodotPool $Godot $Root $Logs @($Jobs) -Minutes 10) {
    $Line = $Run.Out | Where-Object { $_ -match '^SIEGE ' } | Select-Object -Last 1
    $Errors = @(($Run.Out + $Run.Err) | Where-Object { $_ -match '^SCRIPT ERROR' } | Select-Object -Unique)
    if ($Line) { $Line.Substring(6) | ConvertFrom-Json }
    if (-not $Line -or $Errors) {
        $Broken = $true
        Write-Host "$($Run.Name): $(if ($Line) { 'script errors' } else { 'no line' })"
        @($Errors + ($Run.Err | Select-Object -Last 5)) | ForEach-Object { Write-Host "    $_" }
    }
}
Remove-Item -Recurse -Force $Logs -ErrorAction SilentlyContinue
if ($Out) {
    $Folder = Split-Path -Parent $Out
    if ($Folder) { New-Item -ItemType Directory -Force $Folder | Out-Null }
    ConvertTo-Json @($Sieges) | Out-File $Out -Encoding utf8
}

function Get-Mean([object[]]$Values) { ($Values | Measure-Object -Average).Average }

function Get-Row([string]$When, [object[]]$Of) {
    $Lost = @($Of | ForEach-Object { 100 * $_.lost })
    $Mean = Get-Mean $Lost
    $Spread = 0.0
    foreach ($Value in $Lost) { $Spread += [Math]::Pow($Value - $Mean, 2) }
    $Error1 = if ($Lost.Count -gt 1) { [Math]::Sqrt($Spread / ($Lost.Count - 1) / $Lost.Count) } else { 0 }
    [pscustomobject]@{
        When = $When
        Sieges = $Of.Count
        Taken = @($Of | Where-Object { $_.end -eq 'taken' }).Count
        Seconds = [Math]::Round((Get-Mean @($Of.seconds)), 1)
        Lost = '{0:0} +- {1:0}' -f $Mean, $Error1
        Levels = '{0:0.0}' -f (Get-Mean @($Of.levels))
        ToShots = '{0:0}' -f (100 * (Get-Mean @($Of.shots)))
    }
}

$Sets = @(@{ When = 'now'; Of = @($Sieges) })
if ($Against) {
    $Before = Get-Content $Against -Raw -Encoding utf8 | ConvertFrom-Json
    $Sets = @(@{ When = 'before'; Of = @($Before) }) + $Sets
}
$Rows = foreach ($Key in 'difficulty', 'castle') {
    foreach ($Value in $(if ($Key -eq 'castle') { $Castles } else { $Difficulties })) {
        foreach ($Set in $Sets) {
            $Of = @($Set.Of | Where-Object { $_.$Key -eq $Value })
            if ($Of) { Get-Row $Set.When $Of | Select-Object @{ n = 'Of'; e = { $Value } }, * }
        }
    }
}
$Rows | Format-Table -AutoSize | Out-String -Width 120
if ($Broken) { exit 1 }
