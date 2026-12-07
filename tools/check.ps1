# Every check before a commit, in one go, with one line per check.
#
#   tools\check.ps1                 # rule check, name check, data validator, importer tests, unit tests, smoke tests
#   tools\check.ps1 -Quick          # only the quick ones (no unit or smoke tests): for doc or tool changes
#   tools\check.ps1 -Changed        # unit tests and smoke groups only for what changed since main (run all before merging)
#   tools\check.ps1 -Skip smoke     # leave some out: rules, names, data, importer, unit, smoke
#   tools\check.ps1 -Godot C:\path\to\godot_console.exe
#
# Prints "checks passed" when all did; otherwise the failing lines of each check
# that failed, and exits with 1. Unit and smoke tests run at the same time.
# Godot is found by tools\find-godot.ps1. A stale class list (after a merge with new
# classes) is noticed and refreshed with one `godot --import` before the Godot checks.

param(
    [string]$Godot,
    [switch]$Quick,
    [switch]$Changed,
    [ValidateSet('rules', 'names', 'data', 'importer', 'unit', 'smoke')][string[]]$Skip = @()
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot\..").Path
if ($Quick) { $Skip += 'unit', 'smoke' }
$Python = @('python', 'python3', 'py' | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue })[0]
if (-not $Python) { throw 'Python not found' }

$Logs = Join-Path ([IO.Path]::GetTempPath()) "h3-check-$PID"
New-Item -ItemType Directory -Force $Logs | Out-Null
$Watch = [Diagnostics.Stopwatch]::StartNew()

# -Changed: the files changed since this branch left main (committed or not), and
# the unit tests and smoke groups that name them: a test file that changed, one
# named after a changed script or naming its class_name or file name, and a smoke
# group naming the same. A changed data file brings the tests naming that file.
$UnitTests = @()
$SmokeGroups = @()
if ($Changed) {
    $Base = git -C $Root merge-base main HEAD
    $Files = @(@(git -C $Root diff --name-only $Base) + @(git -C $Root ls-files --others --exclude-standard) |
        Where-Object { $_ } | Select-Object -Unique)
    $Words = @()
    foreach ($File in $Files) {
        if ($File -match '^test/unit/.+\.gd$') { $UnitTests += "res://$File"; continue }
        if ($File -match '^test/smoke/(\w+)\.gd$' -and $Matches[1] -ne 'smoke_group') { $SmokeGroups += $Matches[1]; continue }
        if ($File -match '\.gd$' -and (Test-Path (Join-Path $Root $File))) {
            $Words += [IO.Path]::GetFileName($File)
            $Class = Select-String -Path (Join-Path $Root $File) -Pattern '^class_name\s+(\w+)' -List
            if ($Class) { $Words += $Class.Matches[0].Groups[1].Value }
        } elseif ($File -match '^data/(\w+)\.json$') {
            $Words += "$($Matches[1]).json"
        }
    }
    if ($Words) {
        $Pattern = ($Words | Select-Object -Unique | ForEach-Object { '\b' + [regex]::Escape($_) + '\b' }) -join '|'
        $UnitRoot = Join-Path $Root 'test\unit'
        foreach ($Test in Get-ChildItem $UnitRoot -Recurse -Filter 'test_*.gd') {
            $Named = $Words | Where-Object { $Test.BaseName -eq "test_$([IO.Path]::GetFileNameWithoutExtension($_))" }
            if ($Named -or (Select-String -Path $Test.FullName -Pattern $Pattern -List)) {
                $UnitTests += 'res://test/unit/' + ($Test.FullName.Substring($UnitRoot.Length + 1) -replace '\\', '/')
            }
        }
        foreach ($Group in Get-ChildItem (Join-Path $Root 'test\smoke') -Filter '*.gd' | Where-Object { $_.BaseName -ne 'smoke_group' }) {
            if (Select-String -Path $Group.FullName -Pattern $Pattern -List) { $SmokeGroups += $Group.BaseName }
        }
    }
    $UnitTests = @($UnitTests | Select-Object -Unique)
    $SmokeGroups = @($SmokeGroups | Select-Object -Unique)
    if (-not $UnitTests) { $Skip += 'unit' }
    if (-not $SmokeGroups) { $Skip += 'smoke' }
    "      changed since main: $($Files.Count) file(s); unit test files: $($UnitTests.Count); smoke: $(if ($SmokeGroups) { $SmokeGroups -join ', ' } else { 'none' })"
}

$NeedsGodot = @('data', 'unit', 'smoke' | Where-Object { $Skip -notcontains $_ })
if ($NeedsGodot) { $Godot = & "$PSScriptRoot\find-godot.ps1" $Godot }

# Starts a check without waiting; its output goes to files (PowerShell 5.1 turns a
# native command's stderr into errors otherwise).
function Start-Check([string]$Name, [string]$Program, [string[]]$Arguments) {
    $Quoted = $Arguments | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }
    $Process = Start-Process $Program -ArgumentList $Quoted -WorkingDirectory $Root -NoNewWindow -PassThru `
        -RedirectStandardOutput "$Logs\$Name.out" -RedirectStandardError "$Logs\$Name.err"
    $null = $Process.Handle   # without the handle held, a finished process has no exit code
    [pscustomobject]@{ Name = $Name; Process = $Process }
}

# Waits for a check and gives its exit code and every line it wrote.
function Wait-Check($Check) {
    $Check.Process.WaitForExit()
    $Lines = @(Get-Content "$Logs\$($Check.Name).out" -ErrorAction SilentlyContinue) +
        @(Get-Content "$Logs\$($Check.Name).err" -ErrorAction SilentlyContinue)
    [pscustomobject]@{ Code = $Check.Process.ExitCode; Lines = $Lines }
}

# Godot's list of class_name scripts (.godot/global_script_class_cache.cfg) goes stale
# when a merge brings new or moved classes, and the tests then fail on unknown
# classes. Each class_name script must be listed at its path, and each listed path
# must still exist; otherwise Godot imports the project once before the checks.
function Update-ClassCache {
    $Cache = Join-Path $Root '.godot\global_script_class_cache.cfg'
    $Listed = @{}
    if (Test-Path $Cache) {
        $Text = [IO.File]::ReadAllText($Cache)
        foreach ($M in [regex]::Matches($Text, '"class": &"(\w+)",[^}]*?"path": "res://([^"]+)"')) {
            $Listed[$M.Groups[1].Value] = $M.Groups[2].Value
        }
    }
    $Stale = -not (Test-Path $Cache)
    foreach ($Folder in 'scripts', 'ui', 'test', 'tools') {
        if ($Stale) { break }
        foreach ($File in Get-ChildItem (Join-Path $Root $Folder) -Recurse -Filter *.gd -ErrorAction SilentlyContinue) {
            $Line = Select-String -Path $File.FullName -Pattern '^class_name\s+(\w+)' -List
            if (-not $Line) { continue }
            $Path = $File.FullName.Substring($Root.Length + 1) -replace '\\', '/'
            if ($Listed[$Line.Matches[0].Groups[1].Value] -ne $Path) { $Stale = $true; break }
        }
    }
    foreach ($Path in $Listed.Values) {
        if (-not (Test-Path (Join-Path $Root $Path))) { $Stale = $true }
    }
    if (-not $Stale) { return }
    "      (the class list was stale: importing the project once)"
    $null = Wait-Check (Start-Check 'import' $Godot @('--headless', '--path', '.', '--import'))
}
if ($NeedsGodot) { Update-ClassCache }

$Failed = @()
# One line per check: ok or FAIL with its summary; a failure also lists its first
# 40 detail lines and is remembered for the exit code.
function Show-Result([string]$Label, [bool]$Passed, [string]$Summary, [string[]]$Detail) {
    if ($Passed) { "ok    $Label$(if ($Summary) { ": $Summary" })"; return }
    $script:Failed += $Label
    "FAIL  $Label$(if ($Summary) { ": $Summary" })"
    $Detail | Select-Object -First 40 | ForEach-Object { "      $_" }
}

# The slow ones start first and run beside the quick ones.
$Unit = if ($Skip -notcontains 'unit') {
    $GutArguments = @('--headless', '--path', '.', '-s', 'addons/gut/gut_cmdln.gd')
    if ($Changed) {
        # The project's config with only the chosen test files (its dirs would add all).
        $Config = Get-Content (Join-Path $Root '.gutconfig.json') -Raw | ConvertFrom-Json
        $Config.dirs = @()
        $Config | Add-Member -NotePropertyName tests -NotePropertyValue $UnitTests -Force
        $ConfigPath = Join-Path $Logs 'gutconfig.json'
        [IO.File]::WriteAllText($ConfigPath, ($Config | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
        $GutArguments += "-gconfig=$ConfigPath"
    }
    Start-Check 'unit' $Godot $GutArguments
}
$Smoke = if ($Skip -notcontains 'smoke') {
    $SmokeArguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "$PSScriptRoot\smoke.ps1", '-Godot', $Godot)
    if ($Changed) { $SmokeArguments += @('-Groups', ($SmokeGroups -join ',')) }
    Start-Check 'smoke' 'powershell' $SmokeArguments
}

if ($Skip -notcontains 'rules') {
    $Result = Wait-Check (Start-Check 'rules' $Python @('tools/check_rules.py'))
    Show-Result 'rule check' ($Result.Code -eq 0) '' $Result.Lines
}
if ($Skip -notcontains 'names') {
    $Result = Wait-Check (Start-Check 'names' $Python @('tools/check_names.py'))
    Show-Result 'name check' ($Result.Code -eq 0) '' $Result.Lines
}
if ($Skip -notcontains 'data') {
    $Result = Wait-Check (Start-Check 'data' $Godot @('--headless', '--path', '.', '--script', 'tools/validate_data.gd'))
    $Summary = "$($Result.Lines | Where-Object { $_ -match '^validate_data: \d+ error' } | Select-Object -Last 1)" -replace '^validate_data: ', ''
    $Passed = $Result.Code -eq 0 -and $Summary -match '^0 error'
    Show-Result 'data validator' $Passed $Summary ($Result.Lines | Where-Object { $_ -match '^(error|ERROR|SCRIPT ERROR)' })
}
if ($Skip -notcontains 'importer') {
    $Result = Wait-Check (Start-Check 'importer' $Python @('-B', '-m', 'unittest', 'discover', 'test'))
    $Summary = "$($Result.Lines | Where-Object { $_ -match '^Ran \d+ test' } | Select-Object -Last 1)" -replace ' in [\d.]+s$', ''
    Show-Result 'importer tests' ($Result.Code -eq 0) $Summary ($Result.Lines | Where-Object { $_ -match '^(FAIL|ERROR|AssertionError|\s+File )' })
}
if ($Unit) {
    $Result = Wait-Check $Unit
    $Count = @{}
    foreach ($Line in $Result.Lines) {
        if ($Line -match '^(Passing Tests|Failing Tests|Risky/Pending)\s+(\d+)') { $Count[$Matches[1]] = [int]$Matches[2] }
    }
    $Summary = "$([int]$Count['Passing Tests']) passed"
    if ($Count['Failing Tests']) { $Summary += ", $($Count['Failing Tests']) failed" }
    if ($Count['Risky/Pending']) { $Summary += ", $($Count['Risky/Pending']) pending" }
    # GUT skips a test file it can't load (a parse error) with only a warning, and
    # still exits 0: its tests would silently not run.
    $Unloaded = @($Result.Lines | ForEach-Object { $_ -replace '\x1b\[[\d;]*m', '' } |
        Where-Object { $_ -match 'Ignoring script (\S+) because it does not extend GutTest' } | ForEach-Object { $Matches[1] })
    if ($Unloaded) { $Summary += ", not loaded: $($Unloaded -join ', ')" }
    $Passed = $Result.Code -eq 0 -and $Count.ContainsKey('Passing Tests') -and -not $Count['Failing Tests'] -and -not $Unloaded
    # A failed test's name is the "- test_..." line above its [Failed] line.
    $Detail = @()
    for ($i = 0; $i -lt $Result.Lines.Count; $i++) {
        if ($Result.Lines[$i] -match '\[Failed\]|SCRIPT ERROR|Parse Error') {
            $Detail += ($Result.Lines[[Math]::Max(0, $i - 1)..[Math]::Min($Result.Lines.Count - 1, $i + 2)] -replace '\x1b\[[\d;]*m', '')
        }
    }
    if (-not $Passed -and -not $Detail) { $Detail = $Result.Lines | Select-Object -Last 15 }
    Show-Result 'unit tests' $Passed $Summary $Detail
}
if ($Smoke) {
    $Result = Wait-Check $Smoke
    $Summary = "$($Result.Lines | Where-Object { $_ -match '^smoke: ' } | Select-Object -Last 1)" -replace '^smoke: ', ''
    Show-Result 'smoke tests' ($Result.Code -eq 0) $Summary ($Result.Lines | Where-Object { $_ -notmatch '^smoke: ' })
}

Remove-Item -Recurse -Force $Logs -ErrorAction SilentlyContinue
$Seconds = [int]$Watch.Elapsed.TotalSeconds
if ($Failed) {
    "checks FAILED: $($Failed -join ', ') ($Seconds s)"
    exit 1
}
"checks passed ($Seconds s)"
