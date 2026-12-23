# Commit only the named files, so parallel sessions never pick up each other's staged
# work. (It no longer waits in the git queue: that is off since 2026-12-01.)
#
#   tools\commit.ps1 -Message "Fix the Frost Ring" scripts/spells/frost_ring.gd data/spells.json
#
# Files are staged (new, changed or deleted) and committed with a pathspec, so anything
# else staged in this folder stays out of the commit. A new script's .uid file comes
# along. The pre-commit hook runs as usual.
# A commit on main is then pushed to the `backup` remote.

param(
    [Parameter(Mandatory)][string]$Message,
    [Parameter(Mandatory, ValueFromRemainingArguments)][string[]]$Files
)
$ErrorActionPreference = 'Stop'

# Git's progress and the hook's "check_rules: OK" go to stderr; Windows PowerShell
# would take them for errors and stop. Success is told by $LASTEXITCODE alone.
function Invoke-Git {
    $ErrorActionPreference = 'Continue'
    & git @args 2>&1 | ForEach-Object { "$_" }
}

# "a,b" arrives as one string when called through powershell -File.
$Files = @($Files | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
# So does "a b" when quoted as one. A name with a space in it stays whole: it is only
# taken apart when no such file is known and every part of it is one.
function Test-Known([string]$Path) {
    [bool]((Test-Path -LiteralPath $Path) -or (git ls-files -- $Path) -or (git ls-tree --name-only HEAD -- $Path))
}
$Files = @(foreach ($File in $Files) {
        $Parts = @($File -split '\s+')
        if ($Parts.Count -gt 1 -and -not (Test-Known $File) -and -not ($Parts | Where-Object { -not (Test-Known $_) })) { $Parts } else { $File }
    })
# A script's .uid file (Godot's id for it) goes with it, or Godot makes a new one in
# the main folder after a merge, and that untracked file then stops the next merge.
$Uids = @()
foreach ($File in $Files) {
    if ($File -notmatch '\.(gd|gdshader)$' -or -not (Test-Path $File)) { continue }
    $Uid = "$File.uid"
    if ($Files -contains $Uid -or (git ls-files -- $Uid)) { continue }
    if (Test-Path $Uid) {
        $Uids += $Uid
    } else {
        Write-Warning "$File has no .uid yet: run 'godot --headless --path . --import' and commit $Uid too."
    }
}
if ($Uids) {
    "Committing the scripts' .uid files too: $($Uids -join ', ')"
    $Files += $Uids
}
$msgFile = [IO.Path]::GetTempFileName()
[IO.File]::WriteAllText($msgFile, $Message, (New-Object Text.UTF8Encoding $false))

try {
    git rev-parse -q --verify MERGE_HEAD *> $null
    if (-not $LASTEXITCODE) { throw 'A merge is in progress in this folder; finish it (git commit) before committing single files' }
    # A file already removed with `git rm` is in neither the folder nor the index, so
    # `git add` would refuse it; the commit below still takes its deletion.
    $ToAdd = @($Files | Where-Object { (Test-Path $_) -or (git ls-files -- $_) })
    if ($ToAdd) {
        Invoke-Git add -- @ToAdd
        if ($LASTEXITCODE) { throw 'git add failed' }
    }
    Invoke-Git commit -F $msgFile -- @Files
    if ($LASTEXITCODE) { throw 'git commit failed' }
    # On main, the backup drive follows at once (a task branch is left alone; a missing
    # drive is only a warning).
    if ((git branch --show-current) -eq 'main' -and (git remote) -contains 'backup') {
        Invoke-Git push -q backup main
        if ($LASTEXITCODE) { Write-Warning 'Backup not updated (is the backup drive there?)' }
    }
} finally {
    Remove-Item $msgFile -ErrorAction SilentlyContinue
}
