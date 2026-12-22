# The unit tests (GUT), shared out over several Godots at the same time.
#
#   tools\unit.ps1                                     # all of test\unit
#   tools\unit.ps1 test/unit/test_rivers.gd,test/unit/test_prestige.gd
#   tools\unit.ps1 -Parts 1                            # one Godot, one file after another
#   tools\unit.ps1 -Times                              # with the slowest files, in seconds
#
# Each Godot runs at a fixed 60 frames a second of game time (--fixed-fps), as
# quickly as it can, so waits in game time don't take real time.
#
# A test file always runs whole in one Godot, so its tests may share a file or
# folder. The files are shared out by $Slow below, the same way every time.
# Godot is found by tools\find-godot.ps1; how many run at once is up to
# tools\godot-pool.ps1. Exits with 1 on any failure, on a test file that doesn't
# load, and when a Godot ran fewer files than it was given.

param(
    [string[]]$Files,
    [string]$Godot,
    [ValidateRange(1, 16)][int]$Parts = 4,
    [switch]$Times
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
. "$PSScriptRoot\godot-pool.ps1"

# Roughly how many seconds the slow test files take (-Times shows them); any other
# counts as $Usual. Only the sharing out depends on it, so it needn't be exact.
$Usual = 0.6
$Slow = @{
    test_map_objects = 14; test_siege_town_grounds = 6; test_data_validator = 5; test_skill_effects = 5
    test_start_terrain = 5; test_wished_places = 3; test_world_map = 2; test_real_saves = 2
    test_ultimate_spell_effects = 2; test_save_migration = 2
}

# "a,b" arrives as one string when called through powershell -File.
$Files = @($Files | ForEach-Object { $_ -split ',' } | Where-Object { $_ } |
    ForEach-Object { 'res://' + ($_ -replace '\\', '/' -replace '^res://', '') } | Select-Object -Unique)
if (-not $Files) {
    $Files = @(Get-ChildItem "$Root\test\unit" -Recurse -Filter 'test_*.gd' |
        ForEach-Object { 'res://' + ($_.FullName.Substring($Root.Length + 1) -replace '\\', '/') })
}
foreach ($File in $Files) {
    if (-not (Test-Path (Join-Path $Root ($File -replace '^res://', '')))) { throw "No test file $File" }
}
$Weighed = @($Files | ForEach-Object {
        $Name = [IO.Path]::GetFileNameWithoutExtension($_)
        [pscustomobject]@{ File = $_; Seconds = [double]$(if ($Slow.ContainsKey($Name)) { $Slow[$Name] } else { $Usual }) }
    } | Sort-Object @{ Expression = 'Seconds'; Descending = $true }, File)
# Starting a Godot takes a few seconds, so a handful of quick files share one.
$Sum = ($Weighed | Measure-Object Seconds -Sum).Sum
$Parts = [Math]::Min([Math]::Min($Parts, $Files.Count), [Math]::Max(1, [int][Math]::Ceiling($Sum / 10)))
$Shares = @(1..$Parts | ForEach-Object { [pscustomobject]@{ Name = "unit-$_"; Seconds = 0.0; Files = @() } })
foreach ($Test in $Weighed) {
    $Least = $Shares[0]
    foreach ($Share in $Shares) { if ($Share.Seconds -lt $Least.Seconds) { $Least = $Share } }
    $Least.Files += $Test.File
    $Least.Seconds += $Test.Seconds
}

$Logs = Join-Path ([IO.Path]::GetTempPath()) "h3-unit-$PID"
New-Item -ItemType Directory -Force $Logs | Out-Null
$Watch = [Diagnostics.Stopwatch]::StartNew()
$Jobs = foreach ($Share in $Shares) {
    # The project's config with only this share's test files (its dirs would add all).
    $Config = Get-Content (Join-Path $Root '.gutconfig.json') -Raw | ConvertFrom-Json
    $Config.dirs = @()
    $Config | Add-Member -NotePropertyName tests -NotePropertyValue @($Share.Files | Sort-Object) -Force
    $ConfigPath = Join-Path $Logs "$($Share.Name).json"
    [IO.File]::WriteAllText($ConfigPath, ($Config | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
    $Arguments = @('--headless', '--fixed-fps', '60', '--path', '.', '-s', 'addons/gut/gut_cmdln.gd', "-gconfig=$ConfigPath")
    if ($Times) { $Arguments += "-gjunit_xml_file=$Logs\$($Share.Name).xml" }
    @{ Name = $Share.Name; Arguments = $Arguments }
}
$Results = @(Invoke-GodotPool $Godot $Root $Logs $Jobs)

$Total = @{}
$Unloaded = @()
$Failed = $false
for ($Part = 0; $Part -lt $Results.Count; $Part++) {
    $Result = $Results[$Part]
    $Lines = @(($Result.Out + $Result.Err) | ForEach-Object { $_ -replace '\x1b\[[\d;]*m', '' })
    $Count = @{}
    foreach ($Line in $Lines) {
        # GUT writes 0 as "none", as when every test of a share is pending.
        if ($Line -match '^(Scripts|Passing Tests|Failing Tests|Risky/Pending)\s+(\d+|none)') {
            $Count[$Matches[1]] = if ($Matches[2] -eq 'none') { 0 } else { [int]$Matches[2] }
        }
    }
    foreach ($Key in $Count.Keys) { $Total[$Key] += $Count[$Key] }
    # GUT skips a test file it can't load (a parse error) with only a warning, and
    # still exits 0: its tests would silently not run.
    $Missing = @($Lines | Where-Object { $_ -match 'Ignoring script (\S+) because it does not extend GutTest' } | ForEach-Object { $Matches[1] })
    $Unloaded += $Missing
    $Given = $Shares[$Part].Files.Count
    $AllRan = [int]$Count['Scripts'] -eq $Given
    if ($Result.Code -eq 0 -and $Count.ContainsKey('Passing Tests') -and -not $Count['Failing Tests'] -and -not $Missing -and $AllRan) { continue }
    $Failed = $true
    # A failed test's name is the "- test_..." line above its [Failed] line.
    $Detail = @()
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i] -match '\[Failed\]|SCRIPT ERROR|Parse Error') {
            $Detail += $Lines[[Math]::Max(0, $i - 1)..[Math]::Min($Lines.Count - 1, $i + 2)]
        }
    }
    if (-not $AllRan) { "$($Result.Name) ran $([int]$Count['Scripts']) of its $Given test files" }
    if (-not $Detail) { $Detail = $Lines | Select-Object -Last 15 }
    $Detail
}
if ($Times) {
    $Suites = foreach ($Share in $Shares) {
        $Report = "$Logs\$($Share.Name).xml"
        if (-not (Test-Path $Report)) { continue }
        foreach ($Suite in ([xml](Get-Content $Report -Raw -Encoding UTF8)).SelectNodes('//testsuite')) {
            $Seconds = 0.0
            foreach ($Case in $Suite.SelectNodes('testcase')) { $Seconds += [double]::Parse($Case.time, [Globalization.CultureInfo]::InvariantCulture) }
            [pscustomobject]@{ Seconds = $Seconds; Text = '{0,6:0.0} s  {1}  {2}' -f $Seconds, $Share.Name, $Suite.name }
        }
    }
    $Suites | Sort-Object Seconds -Descending | Select-Object -First 20 | ForEach-Object Text
}
Remove-Item -Recurse -Force $Logs -ErrorAction SilentlyContinue

$Summary = "$([int]$Total['Passing Tests']) passed"
if ($Total['Failing Tests']) { $Summary += ", $($Total['Failing Tests']) failed" }
if ($Total['Risky/Pending']) { $Summary += ", $($Total['Risky/Pending']) pending" }
if ($Unloaded) { $Summary += ", not loaded: $($Unloaded -join ', ')" }
"unit: $Summary ($Parts at once, $([int]$Watch.Elapsed.TotalSeconds) s)"
if ($Failed) { exit 1 }
