# The errors in a Godot run's output, for the run scripts to fail on.
#
#   $Errors = & "$PSScriptRoot\godot-errors.ps1" $Lines
#
# Gives one string per error: its "ERROR: ..." line, then the lines under it that
# say where it came from ("at: ...", the GDScript backtrace), joined with " | ".
# push_error() and the engine's own errors both print "ERROR:"; SCRIPT ERROR
# lines are left to the callers, which already fail on them.
#
# Left out: Godot's notes on leaks at exit (resources, RIDs, ObjectDB), which a
# headless run that quits from a script always prints. They are not game errors.

param([string[]]$Lines = @())
$Ignored = 'leaked at exit|still in use at exit'
for ($i = 0; $i -lt $Lines.Count; $i++) {
    $Line = "$($Lines[$i])"
    if ($Line -notmatch '^ERROR: ' -or $Line -match $Ignored) { continue }
    $Where = @()
    for ($j = $i + 1; $j -lt $Lines.Count -and $Where.Count -lt 4 -and "$($Lines[$j])" -match '^\s+\S'; $j++) {
        $Where += "$($Lines[$j])".Trim()
    }
    (@($Line.Trim()) + $Where) -join ' | '
}
