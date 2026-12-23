# Exports this checkout as the bot's own release build and gives its .exe, for
# tools\autoplay-seeds.ps1 -Release: release code runs scripts about 1.4 times as
# fast as the editor's Godot, and plays the same games.
#
#   $Exe = & tools\bot-build.ps1
#
# The build is kept in .runs\bot-build\<key>\ and used again until something that
# goes into it changes (docs, tools and tests don't). Uncommitted changes count
# too. The preset "Bot" (export_presets.cfg) carries the feature "bot", which lets
# --autoplay start in a release build (scripts/main.gd); players' builds don't.
# Such a build is only the .exe and .pck: it reads the imported art where it lies
# (H3_BOT_ART), and needs APPDATA pointed at a folder of its own, or it would read
# the player's save at the start. Start it through autoplay-seeds.ps1, not by hand.
# Needs Godot's export templates (Editor > Manage Export Templates).

param([string]$Godot)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
. "$PSScriptRoot\godot-pool.ps1"

# 4.7.2.stable from "4.7.2.stable.official.ed1daf0bf".
$Version = "$(& $Godot --version | Select-Object -Last 1)".Trim() -replace '\.official.*$', ''
$Template = Join-Path $env:APPDATA "Godot\export_templates\$Version\windows_release_x86_64.exe"
if (-not (Test-Path -LiteralPath $Template)) { throw "No export template at $Template (Godot: Editor > Manage Export Templates)" }

# What the checkout holds now, committed or not, by git's own hashes: a copy of the
# index takes in every change, and the real index stays as it is.
$Index = [IO.Path]::GetTempFileName()
$Before = $env:GIT_INDEX_FILE
try {
    Copy-Item -LiteralPath (git -C $Root rev-parse --path-format=absolute --git-path index) $Index -Force
    $env:GIT_INDEX_FILE = $Index
    # Notes about line endings come on stderr, which 'Stop' would take for errors.
    $ErrorActionPreference = 'Continue'
    git -C $Root add -A 2>$null
    if ($LASTEXITCODE) { throw 'git add failed on a copy of the index' }
    $Tree = git -C $Root write-tree
    if ($LASTEXITCODE) { throw 'git write-tree failed' }
    $Parts = @(git -C $Root ls-tree $Tree | Where-Object { $_ -notmatch "\t(docs|tools|test|\.claude|\.github|\.vscode)$|\.md$" })
} finally {
    $ErrorActionPreference = 'Stop'
    $env:GIT_INDEX_FILE = $Before
    Remove-Item -LiteralPath $Index -ErrorAction SilentlyContinue
}
$Sha = [Security.Cryptography.SHA1]::Create()
$Bytes = $Sha.ComputeHash([Text.Encoding]::UTF8.GetBytes((@($Version) + $Parts) -join "`n"))
$Key = -join ($Bytes[0..5] | ForEach-Object { $_.ToString('x2') })

$Builds = Join-Path $Root '.runs\bot-build'
$Folder = Join-Path $Builds $Key
$Exe = Join-Path $Folder 'h3bot.exe'
if (-not (Test-Path -LiteralPath $Exe)) {
    # Built beside its place and renamed when whole, as another session may want the same one.
    $Part = Join-Path $Builds "part-$PID"
    New-Item -ItemType Directory -Force "$Part\appdata" | Out-Null
    $Export = Invoke-GodotPool $Godot $Root $Part @(@{ Name = 'export'
            Arguments = @('--headless', '--path', '.', '--export-pack', 'Bot', "$Part\h3bot.pck") }) -Minutes 5
    if ($Export.Code -or -not (Test-Path -LiteralPath "$Part\h3bot.pck")) {
        ($Export.Out + $Export.Err) | Select-Object -Last 15 | ForEach-Object { [Console]::Error.WriteLine($_) }
        throw "The export failed (exit code $($Export.Code)); its output is in $Part"
    }
    try { New-Item -ItemType HardLink -Path "$Part\h3bot.exe" -Target $Template | Out-Null }
    catch { Copy-Item -LiteralPath $Template "$Part\h3bot.exe" }
    try { Rename-Item -LiteralPath $Part $Key }
    catch { if (-not (Test-Path -LiteralPath $Exe)) { throw } }
}
# Windows refuses this while another batch plays from the folder, which keeps it anyway.
try { (Get-Item -LiteralPath $Folder).LastWriteTime = Get-Date } catch { }
# The three used last stay, and any used today: a run may still have it open.
Get-ChildItem $Builds -Directory | Sort-Object LastWriteTime -Descending | Select-Object -Skip 3 |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } |
    ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
$Exe
