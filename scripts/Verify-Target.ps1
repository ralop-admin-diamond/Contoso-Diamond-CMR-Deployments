[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $AppId,
    [Parameter(Mandatory)][string] $EnvironmentId,
    [string] $ReleaseDirectory,
    [string] $PlatformCommit,
    [string] $ActionAppId
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'ReleaseTools.psm1') -Force
$AppId = Assert-Identifier $AppId
$EnvironmentId = Assert-Identifier $EnvironmentId
foreach ($key in @('MS_CLI_SP_CLIENT_ID', 'MS_CLI_SP_CLIENT_SECRET', 'MS_CLI_SP_TENANT_ID')) {
    if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($key))) { throw "Missing protected credential: $key" }
}
if ($env:MS_CLI_USE_SP_AUTH -ne 'true') { throw 'Explicit service-principal authentication is required.' }
$native = Join-Path $PSScriptRoot 'Invoke-NativeText.ps1'
if ((& $native -Executable ms -Arguments @('--version')).Trim() -ne '1.0.1') { throw 'Unexpected pipeline CLI version.' }
$info = (& $native -Executable ms -Arguments @(
    'app', 'info', '--app', $AppId, '--environment-id', $EnvironmentId,
    '--cloud', 'public', '--json', '--non-interactive', '--no-color'
)) | ConvertFrom-Json
if ($info.success -ne $true -or $info.appId -ne $AppId -or $info.environmentId -ne $EnvironmentId -or
    $info.repoType -notin @('Externally provided build (no source)', 'ExternallyProvidedBuild')) {
    throw 'Live target does not match the configured artifact-only app.'
}
if ($ReleaseDirectory) {
    $release = Get-Content -LiteralPath (Join-Path $ReleaseDirectory 'release.json') -Raw | ConvertFrom-Json
    if ($release.appId -ne $AppId -or $release.environmentId -ne $EnvironmentId -or $ActionAppId -ne $AppId -or
        $PlatformCommit -notmatch '^[a-fA-F0-9]{40,64}$' -or -not $info.commit -or
        -not $PlatformCommit.StartsWith([string] $info.commit, [StringComparison]::OrdinalIgnoreCase) -or
        (Get-FileHash -LiteralPath (Join-Path $ReleaseDirectory 'app.zip') -Algorithm SHA256).Hash -ne $release.artifactSha256) {
        throw 'Deployment is not independently verified. Reconcile pending/ambiguous submissions before retrying.'
    }
    Write-Json (Join-Path $ReleaseDirectory "$($release.target)-verification.json") ([ordered]@{
        verified = $true; appId = $AppId; environmentId = $EnvironmentId
        artifactSha256 = $release.artifactSha256; sourceCommit = $release.sourceCommit
        platformCommit = $PlatformCommit; verifiedAtUtc = [datetime]::UtcNow.ToString('o')
    })
}
$info | Select-Object appId, environmentId, commit, repoType | ConvertTo-Json
