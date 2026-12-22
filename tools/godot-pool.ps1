# Runs many Godots without swamping the PC: a set number of slots shared by every
# check on this computer, whichever session or worktree it runs in.
#
#   . "$PSScriptRoot\godot-pool.ps1"
#   Invoke-GodotPool $Godot $Root $Logs @(@{ Name = 'run'; Arguments = @('--headless', ...) }, ...)
#
# Jobs start in the order given, each as soon as a slot is free. Gives one object
# per job, in that order: Name, Code (the exit code), Out and Err (its lines).
# -Minutes stops a job that runs longer than that (counted from its own start).
# -Unshared starts every job at once and takes no slots.
# Slots: half the logical processors, at least 4; the environment variable
# H3_GODOT_SLOTS sets another number. Used by tools\unit.ps1 and tools\smoke.ps1;
# tools\autoplay-seeds.ps1 and tools\autoplay-repeat.ps1 take slots only when
# H3_GODOT_SLOTS is set (the editors' Godots take none).
#
# A slot is a file held open: Windows lets go of it when its holder ends, however
# it ends, so a stopped check never keeps one.

function Get-GodotSlotCount {
    $Set = 0
    if ([int]::TryParse("$env:H3_GODOT_SLOTS", [ref]$Set) -and $Set -gt 0) { return $Set }
    [Math]::Max(4, [int][Math]::Floor([Environment]::ProcessorCount / 2))
}

# A free slot, held until it is disposed; nothing when all are taken.
function Request-GodotSlot {
    $Folder = Join-Path ([IO.Path]::GetTempPath()) 'h3-godot-slots'
    [IO.Directory]::CreateDirectory($Folder) | Out-Null
    foreach ($Number in 1..(Get-GodotSlotCount)) {
        try { return [IO.File]::Open((Join-Path $Folder "$Number.lock"), 'OpenOrCreate', 'ReadWrite', 'None') }
        catch [IO.IOException] { continue }
    }
}

function Invoke-GodotPool([string]$Godot, [string]$Root, [string]$Logs, [object[]]$Jobs, [double]$Minutes = 0, [switch]$Unshared) {
    $Waiting = New-Object System.Collections.Queue
    foreach ($Job in $Jobs) { $Waiting.Enqueue($Job) }
    $Running = @()
    $Done = @{}
    try {
        while ($Waiting.Count -or $Running) {
            while ($Waiting.Count) {
                $Slot = if (-not $Unshared) { Request-GodotSlot }
                if (-not $Slot -and -not $Unshared) { break }
                $Run = [pscustomobject]@{ Name = $Waiting.Peek().Name; Slot = $Slot; Process = $null; Watch = [Diagnostics.Stopwatch]::StartNew() }
                $Running += $Run
                $Quoted = $Waiting.Dequeue().Arguments | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }
                $Run.Process = Start-Process $Godot -ArgumentList $Quoted -WorkingDirectory $Root -NoNewWindow -PassThru `
                    -RedirectStandardOutput "$Logs\$($Run.Name).out" -RedirectStandardError "$Logs\$($Run.Name).err"
                # Without the handle held, a finished process has no exit code to read.
                $null = $Run.Process.Handle
            }
            Start-Sleep -Milliseconds 100
            if ($Minutes -gt 0) {
                $Running | Where-Object { $_.Watch.Elapsed.TotalMinutes -ge $Minutes -and -not $_.Process.HasExited } |
                    ForEach-Object { try { $_.Process.Kill() } catch [InvalidOperationException] {} }
            }
            foreach ($Run in @($Running | Where-Object { $_.Process.HasExited })) {
                $Run.Process.WaitForExit()
                if ($Run.Slot) { $Run.Slot.Dispose() }
                $Done[$Run.Name] = $Run.Process.ExitCode
            }
            $Running = @($Running | Where-Object { -not $Done.ContainsKey($_.Name) })
        }
    } finally {
        $Running | Where-Object { $_.Slot } | ForEach-Object { $_.Slot.Dispose() }
    }
    foreach ($Job in $Jobs) {
        [pscustomobject]@{
            Name = $Job.Name
            Code = $Done[$Job.Name]
            Out = @(Get-Content "$Logs\$($Job.Name).out" -ErrorAction SilentlyContinue)
            Err = @(Get-Content "$Logs\$($Job.Name).err" -ErrorAction SilentlyContinue)
        }
    }
}
