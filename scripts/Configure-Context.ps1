[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $AppId,
    [Parameter(Mandatory)][string] $EnvironmentId,
    [Parameter(Mandatory)][string] $Directory
)
Import-Module (Join-Path $PSScriptRoot 'ReleaseTools.psm1') -Force
$ErrorActionPreference = 'Stop'
$AppId = Assert-Identifier $AppId
$EnvironmentId = Assert-Identifier $EnvironmentId
$Directory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
if (Test-Path -LiteralPath $Directory) { throw 'Context directory must be new.' }
$null = New-Item -ItemType Directory -Path $Directory
Write-Json (Join-Path $Directory 'ms.config.json') ([ordered]@{
    version = '0.0'; appId = $AppId; environmentId = $EnvironmentId
    appDisplayName = 'Managed Runtime public demo'; repoType = 'none'; cloud = 'public'
    buildPath = 'dist'; buildEntryPoint = 'index.html'
    buildCommand = 'node -e "process.exit(0)"'
})
Write-Json (Join-Path $Directory 'package.json') ([ordered]@{
    name = 'managed-runtime-prebuilt-demo'; version = '0.1.0'; private = $true
})
