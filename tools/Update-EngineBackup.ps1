param(
    [Parameter(Mandatory=$true)]
    [string]$GameDir
)

$ErrorActionPreference = 'Stop'
$exe = Join-Path $GameDir 'EventlocationSimulator.exe'
$backup = "$exe.original"

function Get-EngineVersion {
    param([string]$Path)
    $text = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($Path))
    if ($text -match 'Godot Engine v([0-9]+\.[0-9]+(\.[0-9]+)?)\.') {
        return $Matches[1]
    }
    return $null
}

function Test-ModEngine {
    param([string]$Path)
    $text = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($Path))
    return $text.Contains('FSR4: AMD FidelityFX API')
}

if (-not (Test-Path $backup)) {
    Copy-Item $exe $backup
}
else {
    $currentVersion = Get-EngineVersion -Path $exe
    $backupVersion = Get-EngineVersion -Path $backup
    if ($currentVersion -ne $null -and $currentVersion -ne $backupVersion -and -not (Test-ModEngine -Path $exe)) {
        Copy-Item $exe "$backup.new" -Force
        Move-Item "$backup.new" $backup -Force
    }
}
