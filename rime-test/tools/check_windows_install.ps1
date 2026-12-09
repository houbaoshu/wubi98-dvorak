#requires -Version 5.1
param([string]$Repo, [string]$Sha)

$ErrorActionPreference = 'Stop'
$env:WUBI98_DVORAK_SOURCE = "$Repo/$Sha"

function Run-ReadmeCommand {
    $output = & $command 6>&1 | Out-String
    Write-Host $output
    if (-not $output.Contains('Weasel deployment verified')) { throw 'Deployment was not verified.' }
    return $output
}

Start-Transcript -Path 'windows-install.log'
try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ([Security.Principal.WindowsPrincipal]::new($identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Expected an ordinary Windows PowerShell token.'
    }
    $keys = 'HKLM:\SOFTWARE\Rime\Weasel', 'HKLM:\SOFTWARE\WOW6432Node\Rime\Weasel'
    $userDir = Join-Path $env:APPDATA 'Rime'
    if ((Get-ItemProperty $keys -ErrorAction SilentlyContinue) -or (Test-Path $userDir)) {
        throw 'Expected a clean runner without Weasel or user data.'
    }

    $readme = Get-Content -Raw -Encoding UTF8 README.md
    $match = [regex]::Match($readme, '(?ms)^### Windows[^\n]*\n.*?^```powershell\r?\n([^\r\n]+)\r?\n```')
    if (-not $match.Success) { throw 'Missing one-line Windows install command in README.md.' }
    $command = [scriptblock]::Create($match.Groups[1].Value)
    Write-Host "Testing $env:WUBI98_DVORAK_SOURCE in PowerShell $($PSVersionTable.PSVersion)"
    Write-Host $command
    $first = Run-ReadmeCommand
    if (-not $first.Contains('Installing official Weasel 0.17.4.')) { throw 'Expected a first install.' }
    $root = (Get-ItemProperty $keys -ErrorAction SilentlyContinue | Select-Object -First 1).WeaselRoot
    $deployer = Get-Item -LiteralPath (Join-Path $root 'WeaselDeployer.exe')
    $created = $deployer.CreationTimeUtc
    foreach ($name in 'wubi98_ci.extended', 'wubi98_dz.extended', 'wubi98_U.extended', 'py') {
        foreach ($type in 'table', 'prism') {
            if ((Get-Item -LiteralPath "$userDir\build\$name.$type.bin").Length -eq 0) {
                throw "Empty compiled dictionary: $name.$type.bin"
            }
        }
    }
    Write-Host "Verified compiled dictionaries in $userDir\build."

    $db = New-Item -ItemType Directory -Path "$userDir\personal.userdb"
    $wordFile = Join-Path $db.FullName 'user-words.txt'
    Set-Content -LiteralPath $wordFile -Value ([guid]::NewGuid()) -Encoding UTF8
    $wordHash = (Get-FileHash -LiteralPath $wordFile).Hash
    $config = "$userDir\weasel.custom.yaml"
    $configHash = (Get-FileHash -LiteralPath $config).Hash
    Add-Content -LiteralPath $config -Value '# previous configuration'

    $second = Run-ReadmeCommand
    if (-not $second.Contains('skipping installer.') -or $second.Contains('Installing official Weasel') -or
        (Get-Item -LiteralPath $deployer.FullName).CreationTimeUtc -ne $created) { throw 'Weasel was reinstalled.' }
    if ((Get-FileHash -LiteralPath $wordFile).Hash -ne $wordHash) { throw 'The user dictionary changed.' }
    if ((Get-FileHash -LiteralPath $config).Hash -ne $configHash) { throw 'Configuration was not updated.' }
    Write-Host 'Second deployment verified; Weasel skipped, configuration updated, existing user dictionary preserved.'
} finally {
    Stop-Transcript
}
