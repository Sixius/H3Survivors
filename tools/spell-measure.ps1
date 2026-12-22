# What each spell adds at each level: the same Hero, army and crowd with only that
# spell, against the same without any (tools\spell_bench.gd says how it is fought).
#
#   tools\spell-measure.ps1 -Out .runs\spells.json
#   tools\spell-measure.ps1 -Spells bless,curse -Levels 3,4 -Seeds 1,2,3,4,5,6
#   tools\spell-measure.ps1 -Spells blind -Ride       # the Hero rides in a circle: for spells that stop or slow enemies
#   tools\spell-measure.ps1 -List                     # the runs it would make, none started
#   tools\spell-measure.ps1 -From .runs\spells.json   # the table again, none started
#
# Spells: those whose numbers or Ultimate level nobody has measured, unless given.
# No more than three at once unless H3_GODOT_SLOTS says otherwise (sharing the
# checks' slots, tools\godot-pool.ps1).
#
# The crowd has ten times its Hit Points (-Toughness), or added damage would be
# wasted on creatures that fall to one blow anyway: a gain here is the most a
# spell can add, against bosses and stacks rather than plain creatures.
# Damage is per second, by the army and spells together. Gain is the damage over
# the run without a spell at the same seed, in %, +- its standard error over the
# seeds; Harm is the same for the Hit Points the Hero lost (below 0 is safer).
# A gain within two standard errors of 0 is marked "?": more seeds, or no effect.
# Destroy Undead meets the undead, and Animate Dead comes with an undead army,
# each against a base of its own. Not shown: what a spell does once a Day or
# Week, and how it looks. Exits with 1 when a run gives no line or a script fails.

param(
    [string[]]$Spells = @('slow', 'curse', 'weakness', 'misfortune', 'sorrow', 'fortune', 'mirth', 'stone_skin', 'shield',
        'air_shield', 'counterstrike', 'frost_ring', 'resurrection', 'animate_dead', 'bless', 'precision', 'prayer', 'slayer',
        'disrupting_ray', 'blind', 'forgetfulness', 'destroy_undead', 'cure', 'fire_elemental', 'earth_elemental',
        'water_elemental', 'air_elemental'),
    [string[]]$Levels = @('1', '3', '4'),
    [string[]]$Seeds = @('1', '2', '3'),
    [int]$Seconds = 60,
    [int]$Week = 5,
    [int]$HeroLevel = 16,
    [double]$Toughness = 10,
    [string]$Town = 'built',
    [string]$Hero = 'orrin',
    [string]$Foes = 'castle',
    [string]$Difficulty = 'normal',
    [switch]$Ride,
    [string]$Out,
    [string]$From,
    [switch]$List,
    [string]$Godot
)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot\..").Path
# "2,4" arrives as one string when called through powershell -File.
$Spells, $Levels, $Seeds = @($Spells, $Levels, $Seeds) | ForEach-Object { , @($_ -split ',' | Where-Object { $_ }) }

# The spells that need another crowd or another army than the rest.
$OwnFoes = @{ destroy_undead = 'necropolis' }
$OwnHero = @{ animate_dead = 'tamika' }
function Get-Foes([string]$Spell) { if ($OwnFoes[$Spell]) { $OwnFoes[$Spell] } else { $Foes } }
function Get-Hero([string]$Spell) { if ($OwnHero[$Spell]) { $OwnHero[$Spell] } else { $Hero } }

function New-Job([string]$Spell, [string]$Level, [string]$Against, [string]$Rider, [string]$Seed) {
    $Name = "$(if ($Spell) { "$Spell-$Level" } else { 'none' })-$Against-$Rider-$Seed"
    $Arguments = @('--headless', '--fixed-fps', '30', '--path', '.', 'res://tools/spell_bench.tscn', '--',
        "--foes=$Against", "--hero=$Rider", "--seed=$Seed", "--difficulty=$Difficulty", "--town=$Town", "--week=$Week",
        "--level=$HeroLevel", "--for=$Seconds", "--toughness=$Toughness", '--grails=99', "--slot=spell-$Name-$PID")
    if ($Ride) { $Arguments += '--ride' }
    if ($Spell) { $Arguments += "--spell=$Spell", "--spell-level=$Level" }
    @{ Name = $Name; Arguments = $Arguments }
}

$Broken = $false
if ($From) {
    # Into a variable first: 5.1 hands a JSON list on as one object.
    $Read = Get-Content $From -Raw -Encoding utf8 | ConvertFrom-Json
    $Runs = @($Read)
} else {
    $Bases = @($Spells | ForEach-Object { "$(Get-Foes $_)|$(Get-Hero $_)" } | Select-Object -Unique)
    $Jobs = @(
        foreach ($Base in $Bases) { foreach ($Seed in $Seeds) { New-Job '' '' $Base.Split('|')[0] $Base.Split('|')[1] $Seed } }
        foreach ($Spell in $Spells) { foreach ($Level in $Levels) { foreach ($Seed in $Seeds) {
            New-Job $Spell $Level (Get-Foes $Spell) (Get-Hero $Spell) $Seed
        } } }
    )
    if ($List) {
        $Jobs | ForEach-Object { "$($_.Name): $($_.Arguments -join ' ')" }
        "$($Jobs.Count) runs"
        exit 0
    }
    $Godot = & "$PSScriptRoot\find-godot.ps1" $Godot
    . "$PSScriptRoot\godot-pool.ps1"
    if (-not $env:H3_GODOT_SLOTS) { $env:H3_GODOT_SLOTS = '3' }
    $Logs = Join-Path ([IO.Path]::GetTempPath()) "h3-spell-$PID"
    New-Item -ItemType Directory -Force $Logs | Out-Null
    Write-Host "$($Jobs.Count) runs"
    $Runs = @(foreach ($Run in Invoke-GodotPool $Godot $Root $Logs $Jobs -Minutes 10) {
        $Line = $Run.Out | Where-Object { $_ -match '^SPELL ' } | Select-Object -Last 1
        $Errors = @(($Run.Out + $Run.Err) | Where-Object { $_ -match '^SCRIPT ERROR' } | Select-Object -Unique)
        if ($Line) { $Line.Substring(6) | ConvertFrom-Json }
        if (-not $Line -or $Errors) {
            $Broken = $true
            Write-Host "$($Run.Name): $(if ($Line) { 'script errors' } else { 'no line' })"
            @($Errors + ($Run.Err | Select-Object -Last 5)) | ForEach-Object { Write-Host "    $_" }
        }
    })
    Remove-Item -Recurse -Force $Logs -ErrorAction SilentlyContinue
    if ($Out) {
        $Folder = Split-Path -Parent $Out
        if ($Folder) { New-Item -ItemType Directory -Force $Folder | Out-Null }
        ConvertTo-Json $Runs | Out-File $Out -Encoding utf8
    }
}

function Get-Mean([double[]]$Values) { ($Values | Measure-Object -Average).Average }

# "+12.3 +- 1.4", with " ?" when it is within two standard errors of 0.
function Format-Gain([double[]]$Gains) {
    if (-not $Gains) { return '-' }
    $Mean = Get-Mean $Gains
    if ($Gains.Count -lt 2) { return '{0:+0.0;-0.0;0.0} (one seed)' -f $Mean }
    $Spread = 0.0
    foreach ($Gain in $Gains) { $Spread += [Math]::Pow($Gain - $Mean, 2) }
    $StandardError = [Math]::Sqrt($Spread / ($Gains.Count - 1) / $Gains.Count)
    '{0:+0.0;-0.0;0.0} +- {1:0.0}{2}' -f $Mean, $StandardError, $(if ([Math]::Abs($Mean) -le 2 * $StandardError) { ' ?' })
}

function Get-Rate($Run, [double]$Amount) { $Amount / [Math]::Max($Run.seconds, 0.1) }

$Rows = foreach ($Group in $Runs | Group-Object { "$($_.spell)|$($_.level)|$($_.foes)|$($_.hero)" }) {
    $Of = @($Group.Group)
    $One = $Of[0]
    $Gains = @()
    $Harms = @()
    if ($One.spell) {
        foreach ($Run in $Of) {
            $Base = $Runs | Where-Object { -not $_.spell -and $_.seed -eq $Run.seed -and $_.foes -eq $Run.foes -and
                $_.hero -eq $Run.hero } | Select-Object -First 1
            if (-not $Base) { continue }
            $Before = Get-Rate $Base ($Base.army + $Base.spells)
            if ($Before -gt 0) { $Gains += 100 * ((Get-Rate $Run ($Run.army + $Run.spells)) / $Before - 1) }
            $Before = Get-Rate $Base $Base.harm
            if ($Before -gt 0) { $Harms += 100 * ((Get-Rate $Run $Run.harm) / $Before - 1) }
        }
    }
    [pscustomobject]@{
        Spell = if ($One.spell) { $One.spell } else { "(none: $($One.hero) against $($One.foes))" }
        Level = $One.level
        Runs = $Of.Count
        Slain = @($Of | Where-Object { $_.end -eq 'slain' }).Count
        Army = '{0:0}' -f (Get-Mean @($Of | ForEach-Object { Get-Rate $_ $_.army }))
        Spells = '{0:0}' -f (Get-Mean @($Of | ForEach-Object { Get-Rate $_ $_.spells }))
        'Gain %' = if ($One.spell) { Format-Gain $Gains } else { '' }
        'Harm %' = if ($One.spell) { Format-Gain $Harms } else { '{0:0.0}/s' -f (Get-Mean @($Of | ForEach-Object { Get-Rate $_ $_.harm })) }
        Casts = '{0:0.0}' -f (Get-Mean @($Of.casts))
        Mana = '{0:0}' -f (Get-Mean @($Of.mana))
        Healed = '{0:0}' -f (Get-Mean @($Of.healed))
    }
}
$Rows | Format-Table * -AutoSize | Out-String -Width 200
if ($Broken) { exit 1 }
