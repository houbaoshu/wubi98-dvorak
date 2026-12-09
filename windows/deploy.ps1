#requires -Version 5.1
# Deploy the installed configuration using the same profile as the desktop IME.
$ErrorActionPreference = 'Stop'
$settings = Get-ItemProperty -LiteralPath 'HKCU:\Software\Rime\Weasel' -ErrorAction SilentlyContinue
$userDir = $settings.RimeUserDir
if (-not $userDir) { $userDir = Join-Path $env:APPDATA 'Rime' }
$sessionId = (Get-Process -Id $PID).SessionId
$server = Get-Process WeaselServer -ErrorAction SilentlyContinue |
    Where-Object SessionId -eq $sessionId | Select-Object -First 1
if ($server.Path) {
    $weaselRoot = Split-Path -Parent $server.Path
} else {
    $weaselRoot = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Rime\Weasel','HKLM:\SOFTWARE\WOW6432Node\Rime\Weasel' -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty WeaselRoot
}
if (-not $weaselRoot) { throw 'Could not locate Weasel. Check the Weasel installation and current Windows account.' }
$deployer = Join-Path $weaselRoot 'WeaselDeployer.exe'
$started = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
# Weasel compares its entire argument string to "/deploy". Windows PowerShell
# 5.1's Start-Process can append a space and open the settings dialog instead.
$startInfo = [Diagnostics.ProcessStartInfo]::new($deployer, '/deploy')
$startInfo.UseShellExecute = $false
$startInfo.CreateNoWindow = $true
$proc = [Diagnostics.Process]::Start($startInfo)
$proc.WaitForExit()
if ($proc.ExitCode -ne 0) {
    throw "Weasel deployment failed (exit $($proc.ExitCode)). Check write access to '$userDir' and its build files, and the Windows Application event log."
}
$state = [IO.File]::ReadAllText((Join-Path $userDir 'user.yaml'))
if ($state -notmatch '(?m)^\s*last_build_time:\s*(\d+)\s*$' -or [long]$Matches[1] -lt $started) {
    throw "Weasel did not record a successful build in '$userDir' during this deployment."
}
$buildDir = Join-Path $userDir 'build'
foreach ($schema in 'wubi98_ci','wubi98_dz','wubi98_U','py') {
    $custom = [IO.File]::ReadAllText((Join-Path $userDir "$schema.custom.yaml"))
    $compiled = [IO.File]::ReadAllText((Join-Path $buildDir "$schema.schema.yaml"))
    $adapter = 'lua_processor@*weasel_dvorak'
    if ($compiled.Contains($adapter) -ne $custom.Contains($adapter) -or
        ($schema -ne 'py' -and -not $compiled.Contains('lua_processor@*dvorak_remap'))) {
        throw "Compiled $schema does not match the installed keyboard configuration in '$userDir'."
    }
}
Write-Host "Weasel deployment verified in $buildDir"
