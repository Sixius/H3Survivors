# Gives the Godot executable to run headless: the path handed in, else the GODOT
# environment variable, else the clone's `h3.godot` git setting, else `godot` on
# PATH. Used by the other tools. The git setting stays in this clone (its worktrees
# share it; it is never committed) and names the executable or a folder of builds,
# whose newest *_console.exe is taken:
#
#   git config h3.godot "C:\Tools\Godot"
#
#   $Godot = & tools\find-godot.ps1
#   $Godot = & tools\find-godot.ps1 C:\path\to\godot_console.exe

param([string]$Asked)
$ErrorActionPreference = 'Stop'
$Configured = git -C $PSScriptRoot config --get h3.godot 2>$null
if ($Configured -and (Test-Path -LiteralPath $Configured -PathType Container)) {
    $Configured = Get-ChildItem (Join-Path $Configured '*_console.exe') -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
}
foreach ($Candidate in @($Asked, $env:GODOT, $Configured, 'godot')) {
    if (-not $Candidate) { continue }
    $Command = Get-Command $Candidate -ErrorAction SilentlyContinue
    if ($Command) { return $Command.Source }
    if ($Candidate -eq $Asked) { throw "Godot not found at '$Asked'" }
}
throw 'Godot not found: give -Godot <path>, set the GODOT environment variable, or run: git config h3.godot <path>'
