# Separate folder per task, so parallel sessions never share a working copy.
#
#   tools\task-worktree.ps1 new  siege-stage-5   # makes ..\worktrees\siege-stage-5 on branch siege-stage-5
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
$Folder = Join-Path (Split-Path $Main) "worktrees\$Name"

# Windows PowerShell turns git's progress lines on stderr into errors under 'Stop',
# so only the exit code counts here.
function Invoke-Git {
    $ErrorActionPreference = 'Continue'
    git -C $Main @args 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE) { throw "git $args failed" }
}

# Whether git still keeps $Folder as a worktree.
function Test-Listed {
    $Listed = @(git -C $Main worktree list --porcelain | Where-Object { $_ -match '^worktree ' } |
        ForEach-Object { ($_ -replace '^worktree ', '') -replace '/', '\' })
    if (-not $Listed) { throw 'git worktree list gave nothing' }
    $Listed -contains $Folder
}

# The note written once git has let go of a folder it found clean but could not empty:
# only then may a rerun delete a folder that git no longer knows.
function Get-LetGo { Join-Path (git -C $Main rev-parse --absolute-git-dir) "h3-let-go-$Name" }

# Every junction and link in a folder, without looking inside them.
function Get-Links([string]$Path) {
    foreach ($Item in Get-ChildItem -LiteralPath $Path -Force) {
        if ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) { $Item.FullName }
        elseif ($Item.PSIsContainer) { Get-Links $Item.FullName }
    }
}

# Deletes what git left of a worktree it has let go of. Whoever calls it has made
# sure that git found nothing uncommitted there. Any link left in it stops this, so
# that nothing outside the folder (the shared art) can be deleted through one.
function Remove-Leftovers {
    if ((Split-Path $Folder) -ne (Join-Path (Split-Path $Main) 'worktrees') -or $Name -match '^\.+$') {
        throw "$Folder is not a task's folder; nothing was deleted"
    }
    $Links = @(Get-Links $Folder)
    if ($Links) { throw "$Folder still holds a link, so it was left alone; remove by hand: $($Links -join ', ')" }
    foreach ($Try in 1..10) {
        $ErrorActionPreference = 'Continue'
        cmd /c rmdir /s /q "$Folder" 2>&1 | Out-Null
        $ErrorActionPreference = 'Stop'
        if (-not (Test-Path -LiteralPath $Folder)) { return }
        Start-Sleep -Seconds 2
    }
}

switch ($Action) {
    'list' { Invoke-Git worktree list }
    'new' {
        if (-not $Name) { throw 'Give a task name, e.g. siege-stage-5' }
        if (Test-Path $Folder) { throw "$Folder already exists" }
        # Left by an old task of this name whose folder was removed by hand.
        Remove-Item (Get-LetGo) -ErrorAction SilentlyContinue
        Invoke-Git worktree add -b $Name $Folder main
        cmd /c mklink /J "$Folder\assets\imported" "$Main\assets\imported" | Out-Null
        # A link to a folder that isn't there counts as there itself: look inside.
        if (-not (Test-Path "$Folder\assets\imported\*")) {
            Write-Warning "No imported art through the link $Folder\assets\imported: tests that need it are skipped there."
        }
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
        $LetGo = Get-LetGo
        $Listed = Test-Listed
        if (-not $Listed -and -not (Test-Path $LetGo)) {
            throw "git does not know $Folder as a worktree, so it can't tell whether work in it is saved; look through it and remove it by hand"
        }
        if ((git -C $Main branch --show-current) -ne 'main') { throw "The main folder ($Main) is not on branch main" }
        if ($Listed -and (git -C $Folder status --porcelain)) { throw "$Folder has uncommitted changes; commit or discard them first" }
        $On = if ($Listed) { git -C $Folder branch --show-current } else { $Name }
        if ($On -ne $Name) { throw "$Folder is on branch '$On', not $Name, so its work would be left out; merge that by hand" }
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
            if (Test-Path $Link) { throw "Merged $Name into main, but the link $Link could not be removed; remove it (not the art in it) and run 'done $Name' again." }
        }
        # A file Godot or the checks have only just let go of can still be held for a
        # moment on Windows: try again for a while before giving up. When git fails half
        # way it has already forgotten the worktree, and the rest is deleted here.
        if ($Listed) {
            foreach ($Try in 1..10) {
                $ErrorActionPreference = 'Continue'
                git -C $Main worktree remove $Folder 2>&1 | Out-Null
                $ErrorActionPreference = 'Stop'
                $Listed = Test-Listed
                if (-not $Listed) {
                    if (Test-Path $Folder) { New-Item -ItemType File -Force $LetGo | Out-Null }
                    break
                }
                Start-Sleep -Seconds 2
            }
        }
        if (-not $Listed -and (Test-Path $LetGo) -and (Test-Path $Folder)) { Remove-Leftovers }
        if (Test-Path $Folder) {
            throw "Merged $Name into main, but $Folder could not be removed (a file in it is still open). Close what holds it and run 'done $Name' again."
        }
        if (Test-Path $LetGo) { Remove-Item $LetGo }
        Invoke-Git branch -d $Name
        Write-Host "Merged $Name into main and removed $Folder."
    }
}
