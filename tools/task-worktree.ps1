# Separate folder per task, so parallel sessions never share a working copy.
#
#   tools\task-worktree.ps1 new  siege-stage-5   # makes ..\H3 Survivors-siege-stage-5 on branch siege-stage-5
#   tools\task-worktree.ps1 done siege-stage-5   # merges the branch into main, removes the folder and branch
#   tools\task-worktree.ps1 list
#
# The imported HoMM3 art (assets/imported/, git-ignored) is linked from the main
# folder with a junction, so it is never copied or re-extracted. `new` also lets
# Godot import the project once there, so tests can run straight away, and starts
# the worktree with a copy of main's save (user_data/save, GameFolder.DEV_FOLDER).
#
# It works the same from the main folder or from any worktree's copy: the main
# folder is asked from git, not taken from where this script lies.

param(
    [Parameter(Mandatory)][ValidateSet('new', 'done', 'list')][string]$Action,
    [string]$Name
)
$ErrorActionPreference = 'Stop'
# git lists the main folder first, whichever worktree asks.
$Main = (git -C $PSScriptRoot worktree list --porcelain | Select-Object -First 1) -replace '^worktree ', ''
if (-not $Main -or -not (Test-Path $Main)) { throw 'Could not find the main folder (git worktree list)' }
$Main = (Resolve-Path $Main).Path
$Folder = Join-Path (Split-Path $Main) "H3 Survivors-$Name"

# Windows PowerShell turns git's progress lines on stderr into errors under 'Stop',
# so only the exit code counts here.
function Invoke-Git {
    $ErrorActionPreference = 'Continue'
    git -C $Main @args 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE) { throw "git $args failed" }
}

switch ($Action) {
    'list' { Invoke-Git worktree list }
    'new' {
        if (-not $Name) { throw 'Give a task name, e.g. siege-stage-5' }
        if (Test-Path $Folder) { throw "$Folder already exists" }
        Invoke-Git worktree add -b $Name $Folder main
        cmd /c mklink /J "$Folder\assets\imported" "$Main\assets\imported" | Out-Null
        # Main's save as it is now; from here on each folder plays its own.
        $MainSave = Join-Path $Main 'user_data\save'
        if (Test-Path $MainSave) {
            $Into = Join-Path $Folder 'user_data\save'
            New-Item -ItemType Directory -Force $Into | Out-Null
            New-Item -ItemType File (Join-Path $Folder 'user_data\.gdignore') | Out-Null
            Copy-Item "$MainSave\*" $Into -Recurse -Exclude 'game.lock', '*.tmp'
        }
        try {
            $Godot = & "$PSScriptRoot\find-godot.ps1"
            Start-Process $Godot -ArgumentList '--headless', '--path', '.', '--import' -WorkingDirectory $Folder -NoNewWindow -Wait `
                -RedirectStandardOutput "$env:TEMP\h3-import.out" -RedirectStandardError "$env:TEMP\h3-import.err"
        } catch {
            Write-Host "Godot's first import was not run ($_): run 'godot --headless --path . --import' there before the tests."
        }
        Write-Host "Ready: $Folder (branch $Name). Open Godot there."
    }
    'done' {
        if (-not $Name) { throw 'Give the task name' }
        if (-not (Test-Path $Folder)) { throw "$Folder does not exist" }
        if ((git -C $Main branch --show-current) -ne 'main') { throw "The main folder ($Main) is not on branch main" }
        if (git -C $Folder status --porcelain) { throw "$Folder has uncommitted changes; commit or discard them first" }
        if (git -C $Main status --porcelain --untracked-files=no) { throw "Main folder has uncommitted changes; finish those first" }
        Invoke-Git merge --no-ff $Name -m "Merge branch '$Name'"
        # The backup drive follows main (a missing drive is only a warning).
        if ((git -C $Main remote) -contains 'backup') {
            & {
                $ErrorActionPreference = 'Continue'
                git -C $Main push -q backup main 2>&1 | ForEach-Object { "$_" }
                if ($LASTEXITCODE) { Write-Warning 'Backup not updated (is the backup drive there?)' }
            }
        }
        # The junction only, not the art; a rerun after a half-done removal finds it gone.
        $Link = Join-Path $Folder 'assets\imported'
        if ((Test-Path $Link) -and ((Get-Item $Link -Force).Attributes -match 'ReparsePoint')) {
            cmd /c rmdir "$Link"
        }
        # A file Godot or the checks have only just let go of can still be held for a
        # moment on Windows: try again for a while before giving up.
        $Removed = $false
        foreach ($Try in 1..10) {
            git -C $Main worktree remove $Folder 2>&1 | Out-Null
            if (-not $LASTEXITCODE) { $Removed = $true; break }
            Start-Sleep -Seconds 2
        }
        if (-not $Removed) {
            throw "Merged $Name into main, but $Folder could not be removed (a file in it is still open). Close what holds it and run 'done $Name' again."
        }
        Invoke-Git branch -d $Name
        Write-Host "Merged $Name into main and removed $Folder."
    }
}
