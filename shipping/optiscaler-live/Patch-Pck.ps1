param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('patch', 'restore')]
    [string]$Action,

    [Parameter(Mandatory=$true)]
    [string]$PckPath,

    [string]$GdcPath
)

$ErrorActionPreference = 'Stop'
$TargetPath = 'scripts/ui/display_settings.gdc'
$HeaderSize = 112
$DirOffsetPos = 0x20
$BackupPath = "$PckPath.fsr4-backup.json"

function Get-Hex {
    param([byte[]]$Data)
    return ([BitConverter]::ToString($Data) -replace '-', '').ToLowerInvariant()
}

function Get-EngineVersion {
    param([byte[]]$Header)
    return "$([BitConverter]::ToUInt32($Header, 8)).$([BitConverter]::ToUInt32($Header, 12)).$([BitConverter]::ToUInt32($Header, 16))"
}

function Read-Backup {
    param([string]$Path)
    $backup = Get-Content -Raw $Path | ConvertFrom-Json
    if ($backup.target -ne $TargetPath) {
        throw 'Backup gehört nicht zu diesem Patch.'
    }
    return $backup
}

function Test-BackupData {
    param([string]$Path, [uint64]$FileBase, $Backup)
    $stream = $null
    try {
        $size = [uint64]$Backup.size
        $offset = $FileBase + [uint64]$Backup.offset
        $stream = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
        if ($offset -gt [uint64]$stream.Length -or $size -gt [uint64]$stream.Length - $offset -or $size -gt [int]::MaxValue) {
            return $false
        }
        $stream.Position = $offset
        $reader = New-Object System.IO.BinaryReader($stream)
        $data = $reader.ReadBytes([int]$size)
        return $data.Length -eq $size -and (Get-Hex -Data (Get-Md5 -Data $data)) -eq $Backup.md5
    }
    catch {
        return $false
    }
    finally {
        if ($stream -ne $null) {
            $stream.Dispose()
        }
    }
}

function Read-Pck {
    param([string]$Path)
    $stream = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    try {
        $reader = New-Object System.IO.BinaryReader($stream)
        $header = $reader.ReadBytes($HeaderSize)
        if ($header.Length -ne $HeaderSize -or [System.Text.Encoding]::ASCII.GetString($header, 0, 4) -ne 'GDPC') {
            throw 'Keine gültige Godot-PCK-Datei.'
        }
        $fileBase = [BitConverter]::ToUInt64($header, 0x18)
        $dirOffset = [BitConverter]::ToUInt64($header, $DirOffsetPos)
        $stream.Position = $dirOffset
        $count = $reader.ReadUInt32()
        $entries = @()
        for ($i = 0; $i -lt $count; $i++) {
            $pathLen = $reader.ReadUInt32()
            $pathBytes = $reader.ReadBytes($pathLen)
            $offset = $reader.ReadUInt64()
            $size = $reader.ReadUInt64()
            $md5 = $reader.ReadBytes(16)
            $flags = $reader.ReadUInt32()
            $pathText = [System.Text.Encoding]::UTF8.GetString($pathBytes).TrimEnd([char]0)
            $entries += [pscustomobject]@{
                PathBytes = $pathBytes
                Path = $pathText
                Offset = $offset
                Size = $size
                Md5 = $md5
                Flags = $flags
            }
        }
        return @{ Header = $header; Entries = $entries; FileBase = $fileBase }
    }
    finally {
        $stream.Dispose()
    }
}

function Write-Directory {
    param([System.IO.BinaryWriter]$Writer, [array]$Entries)
    $Writer.Write([uint32]$Entries.Count)
    foreach ($entry in $Entries) {
        $Writer.Write([uint32]$entry.PathBytes.Length)
        $Writer.Write([byte[]]$entry.PathBytes)
        $Writer.Write([uint64]$entry.Offset)
        $Writer.Write([uint64]$entry.Size)
        $Writer.Write([byte[]]$entry.Md5)
        $Writer.Write([uint32]$entry.Flags)
    }
}

function Find-TargetEntry {
    param([array]$Entries)
    foreach ($entry in $Entries) {
        if ($entry.Path -eq $TargetPath) {
            return $entry
        }
    }
    throw "$TargetPath nicht in der PCK gefunden."
}

function Get-Md5 {
    param([byte[]]$Data)
    $md5 = [System.Security.Cryptography.MD5]::Create()
    try {
        return $md5.ComputeHash($Data)
    }
    finally {
        $md5.Dispose()
    }
}

function Write-HeaderDirOffset {
    param([System.IO.FileStream]$Stream, [uint64]$Offset)
    $Stream.Position = $DirOffsetPos
    $bytes = [BitConverter]::GetBytes($Offset)
    $Stream.Write($bytes, 0, $bytes.Length)
}

function Verify-Entry {
    param([array]$Entries, [uint64]$Offset, [uint64]$Size, [byte[]]$Md5)
    $entry = Find-TargetEntry -Entries $Entries
    if ($entry.Offset -ne $Offset -or $entry.Size -ne $Size) {
        throw 'Verifikation fehlgeschlagen: Offset/Größe stimmen nicht.'
    }
    if ([BitConverter]::ToString($entry.Md5) -ne [BitConverter]::ToString($Md5)) {
        throw 'Verifikation fehlgeschlagen: MD5 stimmt nicht.'
    }
}

if ($Action -eq 'patch') {
    if (-not $GdcPath) {
        throw 'patch benötigt -GdcPath.'
    }
    $newData = [System.IO.File]::ReadAllBytes($GdcPath)
    $newMd5 = Get-Md5 -Data $newData
    $pck = Read-Pck -Path $PckPath
    $entry = Find-TargetEntry -Entries $pck.Entries
    $engine = Get-EngineVersion -Header $pck.Header
    $backup = $null

    if (Test-Path $BackupPath) {
        $backup = Read-Backup -Path $BackupPath
        $backupEngine = $backup.engine_version
        if ($backupEngine -ne $null -and "$backupEngine" -ne $engine) {
            $backup = $null
        }
        elseif (-not (Test-BackupData -Path $PckPath -FileBase $pck.FileBase -Backup $backup)) {
            if ($backupEngine -ne $null) {
                throw 'Die Originaldaten im PCK-Backup sind beschädigt oder gehören zu einem anderen Spielstand.'
            }
            $backup = $null
        }
        elseif ($backup.patched_md5 -ne $null -and (Get-Hex -Data $entry.Md5) -ne $backup.md5 -and (Get-Hex -Data $entry.Md5) -ne $backup.patched_md5) {
            throw 'Der PCK-Eintrag wurde seit dem letzten Patch verändert; Backup wird nicht ersetzt.'
        }
    }

    $source = if ($backup -eq $null) { $entry } else { $backup }
    $backup = [pscustomobject]@{
        target = $TargetPath
        offset = $source.Offset
        size = $source.Size
        md5 = $(if ($backup -eq $null) { Get-Hex -Data $entry.Md5 } else { $source.md5 })
        flags = $source.Flags
        engine_version = $engine
        patched_md5 = Get-Hex -Data $newMd5
    }
    $backup | ConvertTo-Json | Set-Content -Encoding UTF8 $BackupPath

    $stream = [System.IO.File]::Open($PckPath, 'Open', 'ReadWrite', 'None')
    try {
        $writer = New-Object System.IO.BinaryWriter($stream)
        $stream.Seek(0, [System.IO.SeekOrigin]::End) | Out-Null
        $newOffset = [uint64]$stream.Position
        $writer.Write([byte[]]$newData)
        $newDirOffset = [uint64]$stream.Position

        $entry.Offset = $newOffset - $pck.FileBase
        $entry.Size = [uint64]$newData.Length
        $entry.Md5 = $newMd5
        Write-Directory -Writer $writer -Entries $pck.Entries
        Write-HeaderDirOffset -Stream $stream -Offset $newDirOffset
        $writer.Flush()
    }
    finally {
        $stream.Dispose()
    }

    $verify = Read-Pck -Path $PckPath
    Verify-Entry -Entries $verify.Entries -Offset ($newOffset - $pck.FileBase) -Size ([uint64]$newData.Length) -Md5 $newMd5
    Write-Host "Gepatcht: $TargetPath ($($newData.Length) Bytes)"
}
else {
    if (-not (Test-Path $BackupPath)) {
        throw "Kein Backup gefunden: $BackupPath"
    }
    $backup = Read-Backup -Path $BackupPath

    $pck = Read-Pck -Path $PckPath
    $engine = Get-EngineVersion -Header $pck.Header
    if ($backup.engine_version -ne $null -and "$($backup.engine_version)" -ne $engine) {
        throw "Das Backup gehört zu Godot $($backup.engine_version), die PCK verwendet Godot $engine. Installation nach dem Spielupdate zuerst aktualisieren."
    }
    if (-not (Test-BackupData -Path $PckPath -FileBase $pck.FileBase -Backup $backup)) {
        throw 'Die Originaldaten im PCK-Backup sind nicht mehr vorhanden oder beschädigt. Spielupdate zuerst mit dem Installer einspielen.'
    }
    $entry = Find-TargetEntry -Entries $pck.Entries
    $currentMd5 = Get-Hex -Data $entry.Md5
    if ($backup.patched_md5 -ne $null -and $currentMd5 -ne $backup.md5 -and $currentMd5 -ne $backup.patched_md5) {
        throw 'Der aktuelle PCK-Eintrag gehört weder zum Backup noch zum installierten Patch.'
    }
    $entry.Offset = [uint64]$backup.offset
    $entry.Size = [uint64]$backup.size
    $md5Bytes = [byte[]]::new(16)
    for ($i = 0; $i -lt 16; $i++) {
        $md5Bytes[$i] = [Convert]::ToByte($backup.md5.Substring($i * 2, 2), 16)
    }
    $entry.Md5 = $md5Bytes
    $entry.Flags = [uint32]$backup.flags

    $stream = [System.IO.File]::Open($PckPath, 'Open', 'ReadWrite', 'None')
    try {
        $writer = New-Object System.IO.BinaryWriter($stream)
        $stream.Seek(0, [System.IO.SeekOrigin]::End) | Out-Null
        $newDirOffset = [uint64]$stream.Position
        Write-Directory -Writer $writer -Entries $pck.Entries
        Write-HeaderDirOffset -Stream $stream -Offset $newDirOffset
        $writer.Flush()
    }
    finally {
        $stream.Dispose()
    }

    $verify = Read-Pck -Path $PckPath
    Verify-Entry -Entries $verify.Entries -Offset $entry.Offset -Size $entry.Size -Md5 $entry.Md5
    Write-Host "Wiederhergestellt: $TargetPath"
}
