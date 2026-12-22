# Every check before a commit, in one go, with one line per check.
#
#   tools\check.ps1                 # rule check, name check, data validator, importer tests, unit tests, smoke tests
#   tools\check.ps1 -Quick          # only the quick ones (no unit or smoke tests): for doc or tool changes
#   tools\check.ps1 -Changed        # unit tests and smoke groups only for what changed since main (run all before merging)
#   tools\check.ps1 -Skip smoke     # leave some out: rules, names, data, importer, unit, smoke
#   tools\check.ps1 -Godot C:\path\to\godot_console.exe
#
# Prints "checks passed" when all did; otherwise the failing lines of each check
# that failed, and exits with 1. Unit and smoke tests run at the same time, as many
# Godots at once as tools\godot-pool.ps1 lets every session have together.
# Godot is found by tools\find-godot.ps1. A stale class list (after a merge with new
# classes) is noticed and refreshed with one `godot --import` before the Godot checks.
# Warns when the commit, a file outside docs\ or the imported art changed while the
# checks ran.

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
$StartCommit = git -C $Root rev-parse --short HEAD

# The uncommitted files and their contents, as {path: hash}. Left out: docs, which
# no test reads, and the .uid files Godot makes by itself.
function Get-Edits {
    $Edits = @{}
    $Paths = @(git -C $Root -c core.quotepath=off diff --name-only HEAD) +
        @(git -C $Root -c core.quotepath=off ls-files --others --exclude-standard)
    foreach ($Path in $Paths | Where-Object { $_ -and $_ -notmatch '^docs/|\.uid$' }) {
        $Hash = Get-FileHash -LiteralPath (Join-Path $Root $Path) -ErrorAction SilentlyContinue
        $Edits[$Path] = if ($Hash) { $Hash.Hash } else { 'deleted' }
    }
    $Edits
}
$StartEdits = Get-Edits

# The imported art, as {path: time written and size}: git ignores it, and every
# worktree shares main's. Left out, as no test reads them: the asset browser's own
# lists (.browser_*) and the importer's castle previews (siege_preview\).
function Get-Art {
    $Art = @{}
    $Folder = New-Object IO.DirectoryInfo (Join-Path $Root 'assets\imported')
    if (-not $Folder.Exists) { return $Art }
    foreach ($File in $Folder.EnumerateFiles('*', 'AllDirectories')) {
        if ($File.FullName -notmatch '\\siege_preview\\|\\\.browser_[^\\]*$') { $Art[$File.FullName] = "$($File.LastWriteTimeUtc.Ticks) $($File.Length)" }
    }
    $Art
}
$StartArt = Get-Art

# -Changed: the files changed since this branch left main (committed or not), and
# the unit tests and smoke groups that cover them (tools\changed-tests.ps1). A
# renamed file counts by both names: tests may still use the old one.
$UnitTests = @()
$SmokeGroups = @()
if ($Changed) {
    $Base = git -C $Root merge-base main HEAD
    $Files = @(@(git -C $Root diff --name-only --no-renames $Base) + @(git -C $Root ls-files --others --exclude-standard) |
        Where-Object { $_ } | Select-Object -Unique)
    $Tests = & "$PSScriptRoot\changed-tests.ps1" $Files
    $UnitTests = @($Tests.Unit)
    $SmokeGroups = @($Tests.Smoke)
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
    $UnitArguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "$PSScriptRoot\unit.ps1", '-Godot', $Godot)
    if ($Changed) { $UnitArguments += @('-Files', ($UnitTests -join ',')) }
    Start-Check 'unit' 'powershell' $UnitArguments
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
    # A script error stops the check it happens in, and the rest is still counted as clean.
    $ScriptErrors = @($Result.Lines | Where-Object { $_ -match '^SCRIPT ERROR' })
    $Passed = $Result.Code -eq 0 -and $Summary -match '^0 error' -and -not $ScriptErrors
    Show-Result 'data validator' $Passed $Summary ($Result.Lines | Where-Object { $_ -match '^(error|ERROR|SCRIPT ERROR)' })
}
if ($Skip -notcontains 'importer') {
    $Result = Wait-Check (Start-Check 'importer' $Python @('-B', '-m', 'unittest', 'discover', 'test'))
    $Summary = "$($Result.Lines | Where-Object { $_ -match '^Ran \d+ test' } | Select-Object -Last 1)" -replace ' in [\d.]+s$', ''
    Show-Result 'importer tests' ($Result.Code -eq 0) $Summary ($Result.Lines | Where-Object { $_ -match '^(FAIL|ERROR|AssertionError|\s+File )' })
}
if ($Unit) {
    $Result = Wait-Check $Unit
    $Summary = "$($Result.Lines | Where-Object { $_ -match '^unit: ' } | Select-Object -Last 1)" -replace '^unit: ', ''
    Show-Result 'unit tests' ($Result.Code -eq 0 -and $Summary) $Summary ($Result.Lines | Where-Object { $_ -notmatch '^unit: ' })
}
if ($Smoke) {
    $Result = Wait-Check $Smoke
    $Summary = "$($Result.Lines | Where-Object { $_ -match '^smoke: ' } | Select-Object -Last 1)" -replace '^smoke: ', ''
    Show-Result 'smoke tests' ($Result.Code -eq 0) $Summary ($Result.Lines | Where-Object { $_ -notmatch '^smoke: ' })
    # A group that passed only when run again: what failed the first time, with its seed.
    if ($Result.Code -eq 0) {
        $InFlaky = $false
        foreach ($Line in $Result.Lines) {
            if ($Line -match '^FLAKY: ') { $InFlaky = $true } elseif ($Line -notmatch '^  ') { $InFlaky = $false }
            if ($InFlaky) { "      $Line" }
        }
    }
}

Remove-Item -Recurse -Force $Logs -ErrorAction SilentlyContinue
$Seconds = [int]$Watch.Elapsed.TotalSeconds
# A merge, commit or edit by another session changes the files under the running tests.
$EndCommit = git -C $Root rev-parse --short HEAD
if ($EndCommit -ne $StartCommit) {
    "WARNING: the commit changed during the checks ($StartCommit to $EndCommit), so they may have tested a mix of both: run them again"
} else {
    $EndEdits = Get-Edits
    $Edited = @(@($StartEdits.Keys) + @($EndEdits.Keys) | Select-Object -Unique |
        Where-Object { $StartEdits[$_] -ne $EndEdits[$_] } | Sort-Object)
    if ($Edited) {
        $More = if ($Edited.Count -gt 5) { " and $($Edited.Count - 5) more" }
        "WARNING: files changed during the checks, so they may have tested a mix: run them again ($(($Edited | Select-Object -First 5) -join ', ')$More)"
    }
}
$EndArt = Get-Art
$Remade = @($EndArt.Keys | Where-Object { $StartArt[$_] -ne $EndArt[$_] }).Count +
    @($StartArt.Keys | Where-Object { -not $EndArt.ContainsKey($_) }).Count
if ($Remade) {
    "WARNING: the imported art changed during the checks ($Remade files), so they may have tested a mix: run them again"
}
if ($Failed) {
    "checks FAILED: $($Failed -join ', ') ($Seconds s)"
    exit 1
}
"checks passed ($Seconds s)"
