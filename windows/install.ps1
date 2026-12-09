#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Target,
    [ValidateSet('Qwerty', 'Dvorak')]
    [string]$InputLayout = 'Qwerty'
)

$ErrorActionPreference = 'Stop'
if (-not $Target) {
    $settings = Get-ItemProperty -LiteralPath 'HKCU:\Software\Rime\Weasel' -ErrorAction SilentlyContinue
    $Target = $settings.RimeUserDir
    if (-not $Target) { $Target = Join-Path $env:APPDATA 'Rime' }
}
$targetDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Target)
if (-not ([IO.DirectoryInfo]$targetDir).Parent) {
    throw 'Choose a user data directory below the volume root.'
}
$targetDir = $targetDir.TrimEnd('\')
$sharedDir = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '../Rime')).FullName
foreach ($sourceDir in $sharedDir, $PSScriptRoot) {
    if (("$targetDir\").StartsWith("$sourceDir\", [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Choose a user data directory outside the configuration source directories.'
    }
}
$backupDir = Join-Path $targetDir ("backups\" + (Get-Date -Format yyyyMMdd-HHmmss) + '-' + [guid]::NewGuid().ToString('N').Substring(0,8))

$stagedPaths = [Collections.Generic.List[string]]::new()
$changes = [Collections.Generic.List[object]]::new()

function Stage-ConfigFile($source, $relative, [switch]$AddLayoutProcessor) {
    $dest = Join-Path $targetDir $relative
    $dir = [IO.Path]::GetDirectoryName($dest)
    $temp = Join-Path $dir ('.' + [IO.Path]::GetFileName($dest) + '.' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [void][IO.Directory]::CreateDirectory($dir)
        $reader = [IO.File]::OpenRead($source)
        try {
            $writer = [IO.File]::Open($temp, 'CreateNew', 'Write', 'None')
            try {
                $stagedPaths.Add($temp)
                $reader.CopyTo($writer)
            } finally { $writer.Dispose() }
        } finally { $reader.Dispose() }
        if ($AddLayoutProcessor) {
            # These four shared customizations end inside their top-level patch map.
            # Append UTF-8 bytes so the original YAML and its BOM survive verbatim.
            $line = '  "engine/processors/@before 0": "lua_processor@*weasel_dvorak"'
            [IO.File]::AppendAllText($temp, "`n$line`n")
        }
        $backup = $null
        if ([IO.File]::Exists($dest)) {
            if ((Get-FileHash -LiteralPath $dest).Hash -eq (Get-FileHash -LiteralPath $temp).Hash) { return }
            $backup = Join-Path $backupDir $relative
        }
        $changes.Add([pscustomobject]@{ Temp = $temp; Dest = $dest; Backup = $backup })
    } catch {
        throw "Staging failed. Source: '$source'. Temporary destination: '$temp'. Config destination: '$dest'. $($_.Exception.GetBaseException().Message)"
    }
}

function Stage-Package {
    # Only ship source files. User dictionaries, build output and sync data can
    # coexist with the source tree or the installed configuration.
    $layoutPatches = 'wubi98_ci.custom.yaml', 'wubi98_dz.custom.yaml', 'wubi98_U.custom.yaml', 'py.custom.yaml'
    foreach ($schemaFile in Get-ChildItem -LiteralPath $sharedDir -File -Filter '*.yaml') {
        if ($schemaFile.Name -in 'squirrel.custom.yaml', 'user.yaml', 'installation.yaml') { continue }
        $addLayout = $InputLayout -eq 'Qwerty' -and $schemaFile.Name -in $layoutPatches
        Stage-ConfigFile $schemaFile.FullName $schemaFile.Name -AddLayoutProcessor:$addLayout
    }
    Stage-ConfigFile (Join-Path $sharedDir 'rime.lua') 'rime.lua'
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $sharedDir 'lua') -File -Recurse) {
        if ($file.Extension -eq '.lua' -or $file.Name -eq 'hotstring.txt') {
            Stage-ConfigFile $file.FullName $file.FullName.Substring($sharedDir.Length + 1)
        }
    }
    if ($InputLayout -eq 'Qwerty') {
        Stage-ConfigFile (Join-Path $PSScriptRoot 'lua/weasel_dvorak.lua') 'lua/weasel_dvorak.lua'
    }
    Stage-ConfigFile (Join-Path $PSScriptRoot 'weasel.custom.yaml') 'weasel.custom.yaml'
}

$installed = 0
try {
    Stage-Package
    foreach ($change in $changes) {
        if ($change.Backup) {
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($change.Backup))
        }
    }
    foreach ($change in $changes) {
        if ($change.Backup) {
            [IO.File]::Replace($change.Temp, $change.Dest, $change.Backup)
        } else {
            [IO.File]::Move($change.Temp, $change.Dest)
        }
        $installed++
    }
} catch {
    if ([IO.Directory]::Exists($backupDir)) { Write-Warning "Backup directory: $backupDir" }
    throw "$($_.Exception.Message) Installed $installed config file(s) in '$targetDir' during this run. Check write access to the user directory and its backup location. For a test install, use -Target with a writable directory."
} finally {
    foreach ($path in $stagedPaths) {
        try { [IO.File]::Delete($path) }
        catch { Write-Warning "Could not remove staging file '$path': $($_.Exception.Message)" }
    }
}
Write-Host "Configuration files copied ($InputLayout) to $targetDir"
if ([IO.Directory]::Exists($backupDir)) { Write-Host "Previous files: $backupDir" }
if ($PSBoundParameters.ContainsKey('Target')) { return }
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
if ([Security.Principal.WindowsPrincipal]::new($identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warning 'Deployment is pending. Run windows\deploy.ps1 from the ordinary PowerShell account that uses Weasel.'
    return
}
& (Join-Path $PSScriptRoot 'deploy.ps1')
