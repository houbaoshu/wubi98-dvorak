#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Source = 'houbaoshu/wubi98-dvorak/main',
    [ValidateSet('Qwerty', 'Dvorak')]
    [string]$InputLayout = 'Qwerty'
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
if ([Security.Principal.WindowsPrincipal]::new($identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this command in the ordinary PowerShell session of the user who will use Weasel.'
}
if ($Source -notmatch '^([\w.-]+/[\w.-]+)/(.+)$') { throw 'Expected owner/repository/ref.' }
$archiveUrl = "https://codeload.github.com/$($Matches[1])/zip/$($Matches[2])"

function Find-Weasel {
    foreach ($view in 'Registry32', 'Registry64') {
        $machine = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', $view)
        try { $root = $machine.OpenSubKey('SOFTWARE\Rime\Weasel') }
        finally { $machine.Dispose() }
        if ($root) {
            try { $dir = $root.GetValue('WeaselRoot') }
            finally { $root.Dispose() }
            if ($dir -and (Test-Path -LiteralPath (Join-Path $dir 'WeaselDeployer.exe') -PathType Leaf)) {
                return $dir
            }
        }
    }
}

$tempRoot = [IO.Path]::GetTempPath()
$work = Join-Path $tempRoot ('wubi98-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
try {
    $archive = Join-Path $work 'config.zip'
    Invoke-WebRequest -UseBasicParsing $archiveUrl -OutFile $archive
    $config = Join-Path $work 'config'
    Expand-Archive -LiteralPath $archive -DestinationPath $config
    $trees = @(Get-ChildItem -LiteralPath $config -Directory)
    if ($trees.Count -ne 1) { throw 'Unexpected repository archive layout.' }
    $install = Join-Path $trees[0].FullName 'windows\install.ps1'
    if (-not (Test-Path -LiteralPath $install -PathType Leaf)) { throw 'Missing windows\install.ps1 in archive.' }

    $existing = Find-Weasel
    if ($existing) {
        Write-Host "Weasel already installed in '$existing'; skipping installer."
    } else {
        $url = 'https://github.com/rime/weasel/releases/download/0.17.4/weasel-0.17.4.0-installer.exe'
        $installer = Join-Path $work 'weasel-0.17.4.0-installer.exe'
        Write-Host 'Installing official Weasel 0.17.4.'
        Invoke-WebRequest -UseBasicParsing $url -OutFile $installer
        if ((Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash -ne
            'CF509534A8F5F8AF9C98ED7CBB8F135439F145A8CBE7E50EDE42BB5B5AB45C29') {
            throw 'Weasel installer SHA-256 mismatch.'
        }
        # Wait for setup itself. Its WeaselServer child stays running after setup.
        $start = [Diagnostics.ProcessStartInfo]::new($installer, '/S')
        $start.UseShellExecute = $true
        $start.Verb = 'runas'
        $setup = [Diagnostics.Process]::Start($start)
        $setup.WaitForExit()
        if ($setup.ExitCode -ne 0 -or -not (Find-Weasel)) {
            throw "Weasel setup failed (exit $($setup.ExitCode))."
        }
    }

    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $install -InputLayout $InputLayout
    if ($LASTEXITCODE -ne 0) { throw "Configuration deployment failed (exit $LASTEXITCODE)." }
} finally {
    $workDir = Get-Item -LiteralPath $work
    if ($workDir.Parent.FullName -eq [IO.Path]::GetFullPath($tempRoot).TrimEnd('\')) {
        Remove-Item -LiteralPath $workDir.FullName -Recurse -Force
    }
}
