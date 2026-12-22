# Which tests cover a set of changed files, for tools\check.ps1 -Changed.
#
#   & tools\changed-tests.ps1 scripts/hero.gd,data/spells.json
#
# Gives one object: Unit (test files, as res:// paths) and Smoke (group names).
# A test file or smoke group is taken when it changed itself or names a changed
# script (its file, class or scene), scene or data file; a unit test also when it
# is named after the script. Smoke groups are taken by $Areas too, and a changed
# game file that brings no group at all brings every group: most scripts are
# only reached through a run, which no test file says. A changed file in
# test/fixtures or test/support brings every unit test.

param([string[]]$Files)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Files = @($Files | ForEach-Object { $_ -split ',' } | Where-Object { $_ } | ForEach-Object { $_ -replace '\\', '/' })

# Smoke groups by where the changed file lies; '*' is every group.
$Areas = [ordered]@{
    '^(project\.godot$|test/smoke\.gd$|test/smoke/smoke_group\.gd$)' = '*'
    '^(scripts/autoload/|scripts/run\w*\.gd$|scenes/run\.tscn$|ui/components/|ui/ui_kit\.gd$)' = '*'
    '^(scripts/spells/|scripts/skills/)' = 'spells', 'run'
    '^scripts/allies/' = 'allies', 'run'
    '^scripts/creature_behaviors/' = 'allies', 'spells', 'run'
    '^(scripts|scenes)/effects/' = 'spells', 'run'
    '^(scripts/map_objects/|scripts/siege/)' = 'map_objects', 'run'
}
$GameFile = '^(scripts|ui|scenes|data)/(?!schemas/).+(?<!\.uid)$'

$SmokeTexts = [ordered]@{}
foreach ($File in Get-ChildItem "$Root\test\smoke" -Filter *.gd | Where-Object BaseName -ne 'smoke_group') {
    $SmokeTexts[$File.BaseName] = [IO.File]::ReadAllText($File.FullName)
}
$Unit = @()
$Smoke = @()
$AllWords = @()
$AllUnit = $false
foreach ($File in $Files) {
    if ($File -match '^test/unit/(.+/)?test_\w+\.gd$') {
        if (Test-Path (Join-Path $Root $File)) { $Unit += "res://$File" }
        continue
    }
    if ($File -match '^test/(fixtures|support)/') { $AllUnit = $true }
    $Groups = @()
    if ($File -match '^test/smoke/(\w+)\.gd$' -and $SmokeTexts.Contains($Matches[1])) { $Groups += $Matches[1] }
    foreach ($Area in $Areas.Keys) {
        if ($File -match $Area) { $Groups += $Areas[$Area] }
    }
    # What a test would call the file. A deleted script still has its file name.
    $Words = @()
    if ($File -match '\.gd$' -and $File -notmatch '^test/smoke') {
        $Name = [IO.Path]::GetFileNameWithoutExtension($File)
        $Words += "$Name.gd", "$Name.tscn"
        $Path = Join-Path $Root $File
        $Class = if (Test-Path $Path) { Select-String -Path $Path -Pattern '^class_name\s+(\w+)' -List }
        if ($Class) { $Words += $Class.Matches[0].Groups[1].Value }
    } elseif ($File -match '^(data/\w+\.json|(scenes|ui)/.+\.tscn)$') {
        $Words += [IO.Path]::GetFileName($File)
    }
    if ($Words) {
        $AllWords += $Words
        $Pattern = '\b(' + (($Words | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')\b'
        $Groups += @($SmokeTexts.Keys | Where-Object { $SmokeTexts[$_] -cmatch $Pattern })
    }
    if ($Groups -contains '*' -or ($File -match $GameFile -and -not $Groups)) { $Groups = @($SmokeTexts.Keys) }
    $Smoke += $Groups
}
if ($AllWords -or $AllUnit) {
    $Pattern = '\b(' + (($AllWords | Select-Object -Unique | ForEach-Object { [regex]::Escape($_) }) -join '|') + ')\b'
    $Names = @($AllWords | ForEach-Object { "test_$([IO.Path]::GetFileNameWithoutExtension($_))" })
    foreach ($Test in Get-ChildItem "$Root\test\unit" -Recurse -Filter 'test_*.gd') {
        if ($AllUnit -or $Names -contains $Test.BaseName -or [IO.File]::ReadAllText($Test.FullName) -cmatch $Pattern) {
            $Unit += 'res://' + ($Test.FullName.Substring($Root.Length + 1) -replace '\\', '/')
        }
    }
}
[pscustomobject]@{
    Unit = @($Unit | Select-Object -Unique)
    Smoke = @($SmokeTexts.Keys | Where-Object { $Smoke -contains $_ })
}
