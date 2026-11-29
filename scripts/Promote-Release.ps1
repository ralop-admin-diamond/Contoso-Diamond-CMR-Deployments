[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $TestReleaseDirectory,
    [Parameter(Mandatory)][string] $AppId,
    [Parameter(Mandatory)][string] $EnvironmentId,
    [Parameter(Mandatory)][string] $OutputDirectory
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'ReleaseTools.psm1') -Force
$TestReleaseDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($TestReleaseDirectory)
$OutputDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$AppId = Assert-Identifier $AppId
$EnvironmentId = Assert-Identifier $EnvironmentId
$parent = Get-Content -LiteralPath (Join-Path $TestReleaseDirectory 'release.json') -Raw | ConvertFrom-Json
$evidence = Get-Content -LiteralPath (Join-Path $TestReleaseDirectory 'test-verification.json') -Raw | ConvertFrom-Json
Assert-TestEvidence $parent $evidence
if ($parent.sourceCommit -notmatch '^[a-fA-F0-9]{40,64}$' -or
    $parent.appId -eq $AppId -or $parent.environmentId -eq $EnvironmentId) {
    throw 'Production must use separate app/environment identities and a pinned source commit.'
}
if (Test-Path -LiteralPath $OutputDirectory) { throw 'Production release directory must be new.' }
$null = New-Item -ItemType Directory -Path $OutputDirectory
$envelope = Join-Path $OutputDirectory 'envelope'
Expand-VerifiedZip (Join-Path $TestReleaseDirectory 'app.zip') $parent.artifactSha256 $envelope
Assert-Envelope $envelope $parent.appId $parent.environmentId
if ((Get-ContentDigest $envelope -ExcludeConfiguration) -ne $parent.payloadSha256 -or
    (Get-ContentDigest (Join-Path $envelope 'client')) -ne $parent.clientAssetsSha256) {
    throw 'Tested payload digest mismatch.'
}
foreach ($file in Get-ConfigurationFiles $envelope) {
    $config = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
    $config.appId = $AppId
    $config.environmentId = $EnvironmentId
    $config.appDisplayName = 'Managed Runtime public demo - Prod'
    Write-Json $file.FullName $config
}
Assert-Envelope $envelope $AppId $EnvironmentId
if ((Get-ContentDigest $envelope -ExcludeConfiguration) -ne $parent.payloadSha256) {
    throw 'Promotion changed non-configuration payload bytes.'
}
$archive = Join-Path $OutputDirectory 'app.zip'
New-PortableZip $envelope $archive
Write-Json (Join-Path $OutputDirectory 'release.json') ([ordered]@{
    schemaVersion = 1; target = 'prod'; appId = $AppId; environmentId = $EnvironmentId
    sourceCommit = $parent.sourceCommit; cliVersion = $parent.cliVersion
    artifactSha256 = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    clientAssetsSha256 = $parent.clientAssetsSha256; payloadSha256 = $parent.payloadSha256
    parentArtifactSha256 = $parent.artifactSha256; testedPlatformCommit = $evidence.platformCommit
    buildPerformed = $false
})
