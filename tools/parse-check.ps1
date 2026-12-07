# Parses GDScript files with Godot, without running the game: a few seconds,
# for a quick look between edits (tools\check.ps1 stays the check before
# committing). Loads them with the autoloads in place (tools/parse_check.gd) and
# prints each parse or type error with its file and line; exits 1 if any. With
# no files given, checks the .gd files git sees as changed or new.
#
#   tools\parse-check.ps1 scripts\hero.gd scripts\spells\fireball.gd
#   tools\parse-check.ps1

[CmdletBinding(PositionalBinding = $false)]
param([string]$Godot, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Files = @())
$ErrorActionPreference = 'Stop'
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
$Root = Split-Path $PSScriptRoot -Parent
if ($Files.Count -eq 0) {
    $Files = @(git -C $Root status --porcelain --untracked-files=all |
        ForEach-Object { $_.Substring(3).Trim('"') -replace '^.* -> ', '' } |
        Where-Object { $_ -like '*.gd' -and (Test-Path -LiteralPath (Join-Path $Root $_)) })
    if ($Files.Count -eq 0) { Write-Output 'no changed .gd files'; exit 0 }
}
$Res = @($Files | ForEach-Object {
    $Full = (Resolve-Path -LiteralPath $_).Path
    'res://' + $Full.Substring($Root.Length + 1).Replace('\', '/')
})
$ErrorActionPreference = 'Continue'
$Lines = @(& $Godot --headless --path $Root -s res://tools/parse_check.gd -- @Res 2>&1 | ForEach-Object { "$_" })
$Code = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
$Errors = @($Lines | Where-Object { $_ -match '^(SCRIPT ERROR|ERROR):|^\s+at: |^PARSE FAILED: ' -and $_ -notmatch 'leaked at exit|still in use at exit' })
foreach ($Path in $Res) {
    $Mark = if ($Lines -contains "PARSE FAILED: $Path") { 'FAIL' } else { 'ok  ' }
    Write-Output "$Mark  $Path"
}
$Errors | Where-Object { $_ -notmatch '^PARSE FAILED: ' } | ForEach-Object { Write-Output "      $($_.Trim())" }
if ($Code -ne 0 -or $Errors.Count -gt 0) { exit 1 }
