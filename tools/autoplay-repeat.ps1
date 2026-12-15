# Plays each seed twice at the same time with the bot's --trace, and says whether
# the two runs were the same game. When they differ: the first lines that differ,
# so the cause can be looked for at that moment of game time (see --trace in
# scripts/debug/autoplay_bot.gd).
#
#   tools\autoplay-repeat.ps1                      # seed 1, one Month
#   tools\autoplay-repeat.ps1 -Seeds 1,2,3 -Months 3
#   tools\autoplay-repeat.ps1 -Every 0.01          # a trace line each frame (default 0.5 s)
#   tools\autoplay-repeat.ps1 -Difficulty hard -Town built -Extra '--hero=orrin'   # as autoplay-seeds.ps1
#
# Exits with 1 when any seed's runs differ. Godot is found by tools\find-godot.ps1.

param(
    [string[]]$Seeds = @('1'),
    [int]$Months = 1,
    [double]$Every = 0.5,
    [string]$Difficulty,
    [string]$Town,
    [string[]]$Extra = @(),
    [string]$Godot
)
$ErrorActionPreference = 'Stop'
# "1,2" arrives as one string when called through powershell -File.
$Seeds = @($Seeds | ForEach-Object { $_ -split ',' } | Where-Object { $_ } | ForEach-Object { [int]$_ })
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
$Logs = Join-Path ([IO.Path]::GetTempPath()) "h3-repeat-$PID"
New-Item -ItemType Directory -Force $Logs | Out-Null
$Trace = [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0}', $Every)

$Runs = foreach ($Seed in $Seeds) {
    foreach ($Try in 1, 2) {
        $Arguments = @('--headless', '--fixed-fps', '60', '--path', '.', '--', "--autoplay=$Months", "--seed=$Seed",
            "--slot=repeat$Seed-$Try-$PID", "--trace=$Trace")
        if ($Difficulty) { $Arguments += "--difficulty=$Difficulty" }
        if ($Town) { $Arguments += "--town=$Town" }
        $Arguments += $Extra
        $Process = Start-Process $Godot -ArgumentList $Arguments -WorkingDirectory $Root -NoNewWindow -PassThru `
            -RedirectStandardOutput "$Logs\$Seed-$Try.out" -RedirectStandardError "$Logs\$Seed-$Try.err"
        $null = $Process.Handle
        [pscustomobject]@{ Seed = $Seed; Try = $Try; Process = $Process }
    }
}
$Runs | ForEach-Object { $_.Process.WaitForExit() }

$Differ = @()
foreach ($Seed in $Seeds) {
    $A = @(Get-Content "$Logs\$Seed-1.out" | Where-Object { $_ -like 'trace *' -or $_ -like 'think *' })
    $B = @(Get-Content "$Logs\$Seed-2.out" | Where-Object { $_ -like 'trace *' -or $_ -like 'think *' })
    $Ends = @(1, 2 | ForEach-Object { "$(Get-Content "$Logs\$Seed-$_.out" | Where-Object { $_ -like 'Ended:*' } | Select-Object -First 1)" })
    $First = -1
    for ($k = 0; $k -lt [Math]::Max($A.Count, $B.Count); $k++) {
        if ($k -ge $A.Count -or $k -ge $B.Count -or $A[$k] -ne $B[$k]) { $First = $k; break }
    }
    if (-not $A) {
        $Differ += $Seed
        "seed ${Seed}: no trace (the run failed); its last lines:"
        Get-Content "$Logs\$Seed-1.out", "$Logs\$Seed-1.err" -ErrorAction SilentlyContinue | Select-Object -Last 10
    } elseif ($First -lt 0) {
        "seed ${Seed}: the same game twice ($($A.Count) lines). $($Ends[0])"
    } else {
        $Differ += $Seed
        "seed ${Seed}: the runs differ from line $First. $($Ends[0]) / $($Ends[1])"
        "  first run:"
        $A[[Math]::Max(0, $First - 1)..[Math]::Min($A.Count - 1, $First)] | ForEach-Object { "    $_" }
        "  second run:"
        $B[[Math]::Max(0, $First - 1)..[Math]::Min($B.Count - 1, $First)] | ForEach-Object { "    $_" }
    }
}
Remove-Item -Recurse -Force $Logs -ErrorAction SilentlyContinue
if ($Differ) { exit 1 }
